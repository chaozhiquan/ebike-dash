import SwiftUI

enum DashTheme {
    static let bg = Color(red: 0.02, green: 0.03, blue: 0.06)
    static let panel = Color.white.opacity(0.05)
    static let panelStroke = Color.white.opacity(0.09)
    static let cyan = Color(red: 0.13, green: 0.83, blue: 0.93)
    static let blue = Color(red: 0.18, green: 0.49, blue: 0.96)
    static let green = Color(red: 0.07, green: 0.72, blue: 0.42)
    static let amber = Color(red: 0.96, green: 0.62, blue: 0.04)
    static let red = Color(red: 0.96, green: 0.25, blue: 0.37)
    static let textDim = Color.white.opacity(0.55)
}

func fmt(_ v: Double, _ digits: Int = 1) -> String { String(format: "%.\(digits)f", v) }

@main
struct EBikeDashApp: App {
    @StateObject private var ble = BLEManager()
    @StateObject private var gps = LocationProvider()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(ble)
                .environmentObject(gps)
                .preferredColorScheme(.dark)
                .onAppear { gps.start() }
        }
    }
}

struct RootView: View {
    var body: some View {
        GeometryReader { geo in
            if geo.size.width > geo.size.height {
                DashboardView()
            } else {
                ConnectView()
            }
        }
        .background(DashTheme.bg.ignoresSafeArea())
    }
}
