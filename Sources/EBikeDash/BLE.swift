import Foundation
import CoreBluetooth

// MARK: - 蚂蚁保护板（ANT BMS）公开协议解析
// 帧格式：DD A5 <cmd> 00 <校验> 77 请求；DD <cmd> <status> <len> <data> <校验> 77 应答
// 基础信息 cmd=0x03，单体电压 cmd=0x04。电流符号约定：正=放电（待实车校准）。

struct BMSLive {
    var voltage: Double = 0        // V
    var current: Double = 0        // A（正=放电，负=充电）
    var soc: Int = 0               // %
    var remainingAh: Double = 0
    var nominalAh: Double = 0
    var cycles: Int = 0
    var tempsC: [Double] = []
    var cellsMV: [Int] = []
    var updatedAt: Date = Date()
    var power: Double { abs(voltage * current) }
    var isCharging: Bool { current < -0.3 }
    var cellSpreadMV: Int {
        guard let mx = cellsMV.max(), let mn = cellsMV.min(), !cellsMV.isEmpty else { return 0 }
        return mx - mn
    }
}

enum ANTParser {
    static func request(cmd: UInt8) -> Data {
        // DD A5 cmd 00 FF (FD-((cmd-3))) ... 按协议：校验 = 0 - (00 + 00) 固定随命令
        // 基础信息：DD A5 03 00 FF FD 77；单体：DD A5 04 00 FF FC 77
        let check: UInt16 = cmd == 0x03 ? 0xFFFD : 0xFFFC
        return Data([0xDD, 0xA5, cmd, 0x00, UInt8(check >> 8), UInt8(check & 0xFF), 0x77])
    }

    /// 从字节流中切出完整帧，返回 (cmd, data) 列表与剩余字节
    static func extractFrames(_ buffer: inout [UInt8]) -> [(cmd: UInt8, data: [UInt8])] {
        var frames: [(UInt8, [UInt8])] = []
        if !buffer.contains(0xDD), buffer.count > 64 { buffer.removeAll() }
        while true {
            guard let start = buffer.firstIndex(of: 0xDD), buffer.count - start >= 4 else { break }
            if start > 0 { buffer.removeFirst(start) }
            let len = Int(buffer[3])
            let total = 4 + len + 3   // 头4 + 数据 + 校验2 + 尾1
            guard buffer.count >= total else { break }
            let frame = Array(buffer.prefix(total))
            guard frame[total - 1] == 0x77 else { buffer.removeFirst(); continue }
            frames.append((frame[1], Array(frame[4..<(4 + len)])))
            buffer.removeFirst(total)
        }
        return frames
    }

    static func parseBasic(_ d: [UInt8]) -> BMSLive? {
        guard d.count >= 22 else { return nil }
        func u16(_ i: Int) -> Int { (Int(d[i]) << 8) | Int(d[i + 1]) }
        var live = BMSLive()
        live.voltage = Double(u16(0)) / 100.0            // 10mV 单位
        let rawCurrent = Int16(bitPattern: UInt16(u16(2)))
        live.current = Double(rawCurrent) / 100.0        // 10mA 单位
        live.remainingAh = Double(u16(4)) / 100.0        // 10mAh 单位
        live.nominalAh = Double(u16(6)) / 100.0
        live.cycles = u16(8)
        live.soc = Int(d[19])
        // 温度：从 22 字节起，每 2 字节一个 NTC，0.1K
        var temps: [Double] = []
        var i = 22
        while i + 1 < d.count, temps.count < 6 {
            let t = Double(u16(i)) / 10.0 - 273.1
            if t > -40, t < 120 { temps.append(t) }
            i += 2
        }
        live.tempsC = temps
        live.updatedAt = Date()
        return live
    }

    static func parseCells(_ d: [UInt8]) -> [Int] {
        var cells: [Int] = []
        var i = 0
        while i + 1 < d.count {
            let mv = (Int(d[i]) << 8) | Int(d[i + 1])
            if mv > 1000, mv < 6000 { cells.append(mv) }
            i += 2
        }
        return cells
    }
}

// MARK: - 蓝牙管理

struct DiscoveredDevice: Identifiable {
    var id: UUID { peripheral.identifier }
    var peripheral: CBPeripheral
    var name: String
    var rssi: Int
    var serviceUUIDs: [String]
    var looksLikeBMS: Bool { serviceUUIDs.contains("FFE0") }
}

final class BLEManager: NSObject, ObservableObject {
    @Published var bluetoothOn = false
    @Published var scanning = false
    @Published var discovered: [DiscoveredDevice] = []
    @Published var connectedName: String? = nil
    @Published var live: BMSLive? = nil
    @Published var statusText: String = "未连接"

    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var writeChar: CBCharacteristic?
    private var rxBuffer: [UInt8] = []
    private var pollTimer: Timer?
    private var pollToggle = false

    private let antService = CBUUID(string: "FFE0")

    func ensureStarted() {
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main)
        }
    }

    func startScan() {
        ensureStarted()
        guard let central, central.state == .poweredOn else { return }
        discovered.removeAll()
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        scanning = true
        statusText = "正在扫描附近蓝牙设备…"
    }

    func stopScan() {
        central?.stopScan()
        scanning = false
    }

    func connect(_ device: DiscoveredDevice) {
        ensureStarted()
        stopScan()
        peripheral = device.peripheral
        device.peripheral.delegate = self
        statusText = "正在连接 \(device.name)…"
        central?.connect(device.peripheral, options: nil)
    }

    func disconnect() {
        if let p = peripheral { central?.cancelPeripheralConnection(p) }
        cleanupConnection()
    }

    private func cleanupConnection() {
        pollTimer?.invalidate()
        pollTimer = nil
        peripheral = nil
        writeChar = nil
        connectedName = nil
        live = nil
        rxBuffer = []
        statusText = "未连接"
    }

    private func send(_ data: Data) {
        guard let p = peripheral, let w = writeChar else { return }
        let type: CBCharacteristicWriteType = w.properties.contains(.write) ? .withResponse : .withoutResponse
        p.writeValue(data, for: w, type: type)
    }

    private func startPolling() {
        pollTimer?.invalidate()
        send(ANTParser.request(cmd: 0x03))
        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.pollToggle.toggle()
            self.send(ANTParser.request(cmd: self.pollToggle ? 0x04 : 0x03))
        }
    }
}

extension BLEManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetoothOn = central.state == .poweredOn
        if !bluetoothOn { statusText = "蓝牙未开启" }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? "未知设备"
        let services = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID])?.map { $0.uuidString } ?? []
        if let idx = discovered.firstIndex(where: { $0.peripheral.identifier == peripheral.identifier }) {
            discovered[idx].rssi = RSSI.intValue
            if discovered[idx].name == "未知设备" { discovered[idx].name = name }
        } else {
            discovered.append(DiscoveredDevice(peripheral: peripheral, name: name, rssi: RSSI.intValue, serviceUUIDs: services))
        }
        discovered.sort { $0.rssi > $1.rssi }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connectedName = peripheral.name ?? "已连接设备"
        statusText = "已连接：\(connectedName!)"
        peripheral.discoverServices([antService])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let msg = "连接失败：\(error?.localizedDescription ?? "未知错误")"
        cleanupConnection()
        statusText = msg
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        cleanupConnection()
    }
}

extension BLEManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else {
            statusText = "未发现蚂蚁保护板服务（FFE0），可能不是蚂蚁板"
            return
        }
        for s in services where s.uuid == antService {
            peripheral.discoverCharacteristics(nil, for: s)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let chars = service.characteristics else { return }
        for c in chars {
            if c.properties.contains(.notify) {
                peripheral.setNotifyValue(true, for: c)
            }
            if c.properties.contains(.write) || c.properties.contains(.writeWithoutResponse) {
                writeChar = c
            }
        }
        if writeChar != nil {
            statusText = "已连接保护板，正在读取数据…"
            startPolling()
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let data = characteristic.value else { return }
        rxBuffer.append(contentsOf: Array(data))
        let frames = ANTParser.extractFrames(&rxBuffer)
        for f in frames {
            switch f.cmd {
            case 0x03:
                if let parsed = ANTParser.parseBasic(f.data) {
                    var merged = parsed
                    if let old = live { merged.cellsMV = old.cellsMV }
                    live = merged
                    statusText = "保护板数据读取中"
                }
            case 0x04:
                if var cur = live {
                    cur.cellsMV = ANTParser.parseCells(f.data)
                    cur.updatedAt = Date()
                    live = cur
                }
            default:
                break
            }
        }
    }
}
