import SwiftUI

struct ConnectView: View {
    @EnvironmentObject var ble: BLEManager
    @EnvironmentObject var gps: LocationProvider
    @State private var showDevices = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 4) {
                    Text("赛车仪表")
                        .font(.system(size: 28, weight: .bold))
                    Text("把手机横过来，就是全屏仪表")
                        .font(.system(size: 13)).foregroundColor(DashTheme.textDim)
                }
                .padding(.top, 18)

                // 电池状态卡
                VStack(spacing: 10) {
                    HStack {
                        Image(systemName: "battery.100percent").foregroundColor(DashTheme.green)
                        Text("电池（保护板）").font(.system(size: 15, weight: .semibold))
                        Spacer()
                        Text(ble.statusText).font(.system(size: 12)).foregroundColor(DashTheme.textDim)
                    }
                    if let l = ble.live {
                        HStack(alignment: .lastTextBaseline, spacing: 4) {
                            Text("\(l.soc)").font(.system(size: 44, weight: .bold, design: .monospaced))
                            Text("%").foregroundColor(DashTheme.textDim)
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("\(fmt(l.voltage)) V · \(fmt(l.current)) A").font(.system(size: 13, design: .monospaced))
                                Text("\(fmt(l.power, 0)) W").font(.system(size: 13, design: .monospaced)).foregroundColor(DashTheme.cyan)
                            }
                        }
                    } else {
                        Text("还没读到数据。连接蚂蚁保护板后，电量、电压、功率会实时显示。")
                            .font(.system(size: 13)).foregroundColor(DashTheme.textDim)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    HStack(spacing: 10) {
                        Button {
                            showDevices = true
                        } label: {
                            Text(ble.connectedName == nil ? "扫描 / 连接保护板" : "切换设备")
                                .font(.system(size: 14, weight: .semibold))
                                .frame(maxWidth: .infinity).padding(.vertical, 11)
                                .background(DashTheme.blue).foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        if ble.connectedName != nil {
                            Button("断开") { ble.disconnect() }
                                .font(.system(size: 14))
                                .padding(.horizontal, 16).padding(.vertical, 11)
                                .background(DashTheme.panel).foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
                .padding(16)
                .background(DashTheme.panel)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(DashTheme.panelStroke, lineWidth: 1))

                // GPS 卡
                VStack(spacing: 8) {
                    HStack {
                        Image(systemName: "location.fill").foregroundColor(DashTheme.cyan)
                        Text("GPS 速度").font(.system(size: 15, weight: .semibold))
                        Spacer()
                        Text(gps.running ? "定位中" : "未启动").font(.system(size: 12)).foregroundColor(DashTheme.textDim)
                    }
                    HStack(alignment: .lastTextBaseline, spacing: 4) {
                        Text("\(Int(gps.speedKmh.rounded()))").font(.system(size: 36, weight: .bold, design: .monospaced))
                        Text("km/h").foregroundColor(DashTheme.textDim)
                        Spacer()
                        Text("本次 \(fmt(gps.distanceKm, 2)) km · 最高 \(fmt(gps.maxSpeedKmh, 0)) km/h")
                            .font(.system(size: 12)).foregroundColor(DashTheme.textDim)
                    }
                }
                .padding(16)
                .background(DashTheme.panel)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(DashTheme.panelStroke, lineWidth: 1))

                VStack(alignment: .leading, spacing: 6) {
                    Text("怎么用").font(.system(size: 14, weight: .semibold))
                    Text("1. 先连上保护板（没有蚂蚁板就只有 GPS 速度）\n2. 把手机横过来，自动进入全屏仪表\n3. 投到车屏：用你投 CarPlay 的办法试投这块屏")
                        .font(.system(size: 13)).foregroundColor(DashTheme.textDim)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(DashTheme.panel)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(DashTheme.panelStroke, lineWidth: 1))
            }
            .padding(16)
        }
        .background(DashTheme.bg.ignoresSafeArea())
        .sheet(isPresented: $showDevices) { DeviceSheet() }
    }
}

struct DeviceSheet: View {
    @EnvironmentObject var ble: BLEManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Text(ble.bluetoothOn ? (ble.scanning ? "正在扫描…" : "扫描已停") : "蓝牙未开启")
                            .foregroundColor(.secondary)
                        Spacer()
                        Button(ble.scanning ? "停止" : "扫描") {
                            ble.scanning ? ble.stopScan() : ble.startScan()
                        }
                    }
                    if let name = ble.connectedName {
                        HStack {
                            Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                            Text(name)
                            Spacer()
                            Button("断开") { ble.disconnect() }.foregroundColor(.red)
                        }
                    }
                }
                Section("附近设备") {
                    ForEach(ble.discovered) { d in
                        Button {
                            ble.connect(d)
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(d.name).foregroundColor(.primary)
                                        if d.looksLikeBMS {
                                            Text("疑似蚂蚁保护板")
                                                .font(.system(size: 10, weight: .semibold))
                                                .padding(.horizontal, 6).padding(.vertical, 2)
                                                .background(Color.green.opacity(0.18)).foregroundColor(.green)
                                                .clipShape(Capsule())
                                        }
                                    }
                                    Text(d.serviceUUIDs.isEmpty ? "无广播服务" : d.serviceUUIDs.joined(separator: " · "))
                                        .font(.system(size: 11)).foregroundColor(.secondary).lineLimit(1)
                                }
                                Spacer()
                                Text("\(d.rssi) dBm").font(.system(size: 12)).foregroundColor(.secondary)
                            }
                        }
                    }
                    if ble.discovered.isEmpty {
                        Text("还没发现设备，点上面「扫描」，把车通电放在手机旁边").foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("连接保护板")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
            .onAppear { if ble.bluetoothOn, ble.discovered.isEmpty { ble.startScan() } }
        }
    }
}
