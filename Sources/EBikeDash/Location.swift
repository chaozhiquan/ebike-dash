import SwiftUI
import CoreLocation

// GPS 速度与里程提供者：仪表盘的速度来自 GPS，不依赖车辆数据
final class LocationProvider: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var speedKmh: Double = 0
    @Published var distanceKm: Double = 0
    @Published var maxSpeedKmh: Double = 0
    @Published var running: Bool = false

    private let manager = CLLocationManager()
    private var lastLocation: CLLocation?
    private var smoothed: Double = 0

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.activityType = .automotiveNavigation
        manager.distanceFilter = 3
    }

    func start() {
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
        running = true
    }

    func stop() {
        manager.stopUpdatingLocation()
        running = false
        speedKmh = 0
        smoothed = 0
    }

    func resetTrip() {
        distanceKm = 0
        maxSpeedKmh = 0
        lastLocation = nil
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last, loc.horizontalAccuracy >= 0, loc.horizontalAccuracy < 50 else { return }
        if let last = lastLocation {
            let d = loc.distance(from: last)
            if d > 2, d < 500 { distanceKm += d / 1000.0 }
        }
        lastLocation = loc
        let raw = loc.speed >= 0 ? loc.speed * 3.6 : 0
        // 简单平滑，避免数字乱跳
        smoothed = smoothed * 0.6 + raw * 0.4
        if raw < 0.8, smoothed < 1.2 { smoothed = 0 }
        speedKmh = smoothed
        if smoothed > maxSpeedKmh { maxSpeedKmh = smoothed }
    }
}
