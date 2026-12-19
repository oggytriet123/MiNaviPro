import Foundation
import CoreLocation

@MainActor
final class LocationService: NSObject, ObservableObject {
    @Published var currentLocation: CLLocation?
    @Published var currentHeading: Double = 0
    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published var isSimulating: Bool = false
    @Published var isSimulationPaused: Bool = false
    @Published var simulationSpeedKmh: Double = 35.0

    var onLocationUpdate: ((CLLocation) -> Void)?

    private let manager = CLLocationManager()
    private var simTimer: Timer?
    private var simRoute: NavRoute?
    private var simDistanceMeters: Double = 0

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.activityType = .automotiveNavigation
        manager.distanceFilter = kCLDistanceFilterNone
        manager.pausesLocationUpdatesAutomatically = false
        authorizationStatus = manager.authorizationStatus
    }

    func requestPermissions() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse:
            manager.requestAlwaysAuthorization()
        default:
            break
        }
        startUpdating()
    }

    func startUpdating() {
        guard !isSimulating else { return }
        let bgModes = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String] ?? []
        if bgModes.contains("location") &&
            (authorizationStatus == .authorizedAlways || authorizationStatus == .authorizedWhenInUse) {
            manager.allowsBackgroundLocationUpdates = true
            manager.showsBackgroundLocationIndicator = true
        }
        manager.startUpdatingLocation()
        if CLLocationManager.headingAvailable() {
            manager.startUpdatingHeading()
        }
    }

    func stopUpdating() {
        manager.stopUpdatingLocation()
        manager.stopUpdatingHeading()
    }

    // MARK: - Route GPS Simulation Mode (Test at home without riding outside)

    func startSimulation(route: NavRoute, speedKmh: Double = 35.0) {
        stopSimulation()
        stopUpdating()

        simRoute = route
        simDistanceMeters = 0
        simulationSpeedKmh = speedKmh
        isSimulating = true
        isSimulationPaused = false

        emitSimulatedLocation()

        let tickInterval = 0.25
        simTimer = Timer.scheduledTimer(withTimeInterval: tickInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isSimulating, !self.isSimulationPaused else { return }
                let metersPerSecond = self.simulationSpeedKmh / 3.6
                self.simDistanceMeters += metersPerSecond * tickInterval
                self.emitSimulatedLocation()
            }
        }
    }

    func stopSimulation() {
        simTimer?.invalidate()
        simTimer = nil
        simRoute = nil
        isSimulating = false
        isSimulationPaused = false
        startUpdating()
    }

    func toggleSimulationPause() {
        isSimulationPaused.toggle()
    }

    private func emitSimulatedLocation() {
        guard let route = simRoute,
              route.coordinates.count >= 2,
              route.cumulativeDistances.count == route.coordinates.count else { return }

        let targetDist = min(simDistanceMeters, route.totalDistanceMeters)
        let coords = route.coordinates
        let cum = route.cumulativeDistances

        var segIdx = 0
        for i in 0..<(cum.count - 1) {
            if targetDist >= cum[i] && targetDist <= cum[i + 1] {
                segIdx = i
                break
            }
            segIdx = i
        }

        let segStart = cum[segIdx]
        let segLen = max(0.001, cum[segIdx + 1] - segStart)
        let t = min(1.0, max(0.0, (targetDist - segStart) / segLen))

        let a = coords[segIdx]
        let b = coords[segIdx + 1]
        let lat = a.latitude + t * (b.latitude - a.latitude)
        let lon = a.longitude + t * (b.longitude - a.longitude)
        let bearing = MapMatcher.bearingDegrees(from: a, to: b)
        let speedMps = isSimulationPaused ? 0 : (simulationSpeedKmh / 3.6)

        let simLocation = CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon),
            altitude: 10,
            horizontalAccuracy: 4.0,
            verticalAccuracy: 5.0,
            course: bearing,
            speed: speedMps,
            timestamp: Date()
        )

        currentLocation = simLocation
        currentHeading = bearing
        onLocationUpdate?(simLocation)

        if targetDist >= route.totalDistanceMeters {
            isSimulationPaused = true
        }
    }
}

extension LocationService: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorizationStatus = status
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                self.startUpdating()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        Task { @MainActor in
            guard !self.isSimulating else { return }
            // Ignore highly inaccurate initial fixes
            if latest.horizontalAccuracy < 0 || latest.horizontalAccuracy > 80 {
                return
            }
            self.currentLocation = latest
            if latest.course >= 0 && latest.speed > 1.0 {
                self.currentHeading = latest.course
            }
            self.onLocationUpdate?(latest)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let h = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        Task { @MainActor in
            guard !self.isSimulating else { return }
            if let loc = self.currentLocation, loc.speed <= 1.0 {
                self.currentHeading = h
            }
        }
    }
}
