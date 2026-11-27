import SwiftUI

// 270° 弧形仪表：从 135° 起扫 270°
struct GaugeArc: View {
    var fraction: Double          // 0...1
    var lineWidth: CGFloat = 14
    var colors: [Color] = [DashTheme.blue, DashTheme.cyan]

    var body: some View {
        ZStack {
            Circle()
                .trim(from: 0, to: 0.75)
                .stroke(Color.white.opacity(0.10), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(135))
            Circle()
                .trim(from: 0, to: max(0.001, 0.75 * min(1, max(0, fraction))))
                .stroke(
                    AngularGradient(colors: colors + [colors.first ?? .blue], center: .center),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(135))
                .shadow(color: (colors.last ?? .cyan).opacity(0.55), radius: 10)
                .animation(.easeOut(duration: 0.25), value: fraction)
        }
    }
}

struct DataCell: View {
    var label: String
    var value: String
    var unit: String
    var accent: Color = .white

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 11, weight: .medium)).foregroundColor(DashTheme.textDim)
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                Text(value)
                    .font(.system(size: 25, weight: .bold, design: .monospaced))
                    .foregroundColor(accent)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text(unit).font(.system(size: 11)).foregroundColor(DashTheme.textDim)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(DashTheme.panel)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(DashTheme.panelStroke, lineWidth: 1))
    }
}

struct DashboardView: View {
    @EnvironmentObject var ble: BLEManager
    @EnvironmentObject var gps: LocationProvider

    private var live: BMSLive? { ble.live }
    private var socFraction: Double { Double(live?.soc ?? 0) / 100.0 }
    private var estRangeKm: Double { Double(live?.soc ?? 0) / 100.0 * 110.0 }
    private var fresh: Bool {
        guard let l = live else { return false }
        return Date().timeIntervalSince(l.updatedAt) < 6
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.03, green: 0.05, blue: 0.11), DashTheme.bg],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 8) {
                // 顶栏：连接状态 + 时钟
                HStack {
                    HStack(spacing: 6) {
                        Circle().fill(fresh ? DashTheme.green : (ble.connectedName != nil ? DashTheme.amber : DashTheme.red))
                            .frame(width: 8, height: 8)
                        Text(ble.connectedName ?? "未连接保护板")
                            .font(.system(size: 12, weight: .medium)).foregroundColor(DashTheme.textDim)
                    }
                    Spacer()
                    TimelineView(.periodic(from: .now, by: 10)) { ctx in
                        Text(ctx.date, format: .dateTime.hour().minute())
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .foregroundColor(DashTheme.textDim)
                    }
                }
                .padding(.horizontal, 16)

                HStack(spacing: 14) {
                    // 左：电量环
                    VStack(spacing: 4) {
                        ZStack {
                            GaugeArc(fraction: socFraction, lineWidth: 12,
                                     colors: [DashTheme.green, DashTheme.cyan])
                            VStack(spacing: 0) {
                                Text(live != nil ? "\(live!.soc)" : "--")
                                    .font(.system(size: 40, weight: .bold, design: .monospaced))
                                Text("% 电量").font(.system(size: 11)).foregroundColor(DashTheme.textDim)
                            }
                        }
                        .frame(width: 128, height: 128)
                        Text(live != nil ? "预估续航 \(fmt(estRangeKm, 0)) km" : "预估续航 -- km")
                            .font(.system(size: 12, weight: .medium)).foregroundColor(DashTheme.textDim)
                    }
                    .frame(width: 148)

                    // 中：速度环
                    ZStack {
                        GaugeArc(fraction: gps.speedKmh / 100.0, lineWidth: 17)
                        VStack(spacing: 0) {
                            Text("\(Int(gps.speedKmh.rounded()))")
                                .font(.system(size: 76, weight: .bold, design: .monospaced))
                            Text("km/h · GPS").font(.system(size: 12)).foregroundColor(DashTheme.textDim)
                            if live == nil {
                                Text("连接保护板后显示电池数据")
                                    .font(.system(size: 10)).foregroundColor(DashTheme.amber).padding(.top, 3)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)

                    // 右：数据格
                    VStack(spacing: 8) {
                        HStack(spacing: 8) {
                            DataCell(label: "电压", value: live != nil ? fmt(live!.voltage) : "--", unit: "V")
                            DataCell(label: "电流", value: live != nil ? fmt(live!.current) : "--", unit: "A")
                        }
                        HStack(spacing: 8) {
                            DataCell(label: "功率", value: live != nil ? fmt(live!.power, 0) : "--", unit: "W", accent: DashTheme.cyan)
                            DataCell(label: "温度", value: live?.tempsC.max() != nil ? fmt(live!.tempsC.max()!) : "--", unit: "°C")
                        }
                        HStack(spacing: 8) {
                            DataCell(label: "单体压差", value: live != nil && !live!.cellsMV.isEmpty ? "\(live!.cellSpreadMV)" : "--", unit: "mV",
                                     accent: (live?.cellSpreadMV ?? 0) > 50 ? DashTheme.amber : .white)
                            DataCell(label: "循环次数", value: live != nil ? "\(live!.cycles)" : "--", unit: "次")
                        }
                    }
                    .frame(width: 300)
                }
                .padding(.horizontal, 14)

                // 底栏：行程
                HStack(spacing: 22) {
                    Label("本次 \(fmt(gps.distanceKm, 2)) km", systemImage: "road.lanes")
                    Label("最高 \(fmt(gps.maxSpeedKmh, 0)) km/h", systemImage: "gauge.high")
                    if let l = live {
                        Label("剩余 \(fmt(l.remainingAh)) / \(fmt(l.nominalAh)) Ah", systemImage: "battery.75percent")
                        if l.isCharging { Label("充电中", systemImage: "bolt.fill").foregroundColor(DashTheme.green) }
                    }
                    Spacer()
                    Button("清零行程") { gps.resetTrip() }
                        .font(.system(size: 11)).foregroundColor(DashTheme.textDim)
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(DashTheme.textDim)
                .padding(.horizontal, 16)
            }
            .padding(.vertical, 8)
        }
    }
}
