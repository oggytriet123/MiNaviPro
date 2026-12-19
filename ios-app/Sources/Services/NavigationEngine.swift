import Foundation
import CoreLocation
import UIKit

enum NavigationPhase: Equatable {
    case idle
    case loadingRoute
    case routePreview
    case navigating
    case rerouting
    case arrived
}

@MainActor
final class NavigationEngine: ObservableObject {
    @Published var phase: NavigationPhase = .idle
    @Published var selectedMode: TravelMode = .motorcycle
    @Published var selectedDestination: DestinationPlace?
    @Published var activeRoute: NavRoute?
    @Published var errorMessage: String?

    // Live high-accuracy telemetry
    @Published var snappedCoordinate: CLLocationCoordinate2D?
    @Published var roadBearingDeg: Double = 0
    @Published var currentSpeedKmh: Int = 0
    @Published var currentLegIndex: Int = 0
    @Published var upcomingStep: RouteStep?
    @Published var followingStep: RouteStep?
    @Published var distanceToNextTurnMeters: Double = 0
    @Published var remainingDistanceMeters: Double = 0
    @Published var etaSeconds: Double = 0
    @Published var crossTrackErrorMeters: Double = 0

    let locationService: LocationService
    let bandSync: BandSyncManager
    let watchStream: WatchStreamClient
    let settings: AppSettings

    private let valhallaService = ValhallaRoutingService()
    private let appleService = AppleRoutingService()

    private var lastMatchedSegmentIndex: Int?
    private var offRouteStartDate: Date?
    private var lastRerouteDate: Date = .distantPast
    private var lastStreamSentDate: Date = .distantPast
    private var lastAlertLevelForStream: Int = 0

    private static let clockFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm"
        return df
    }()

    init(
        locationService: LocationService,
        bandSync: BandSyncManager,
        watchStream: WatchStreamClient,
        settings: AppSettings
    ) {
        self.locationService = locationService
        self.bandSync = bandSync
        self.watchStream = watchStream
        self.settings = settings

        self.locationService.onLocationUpdate = { [weak self] loc in
            self?.handleLocationUpdate(loc)
        }
    }

    func selectDestination(_ place: DestinationPlace) async {
        selectedDestination = place
        await calculateRoute(for: place, mode: selectedMode, isReroute: false)
    }

    func changeTravelMode(_ mode: TravelMode) async {
        selectedMode = mode
        if let dest = selectedDestination, (phase == .routePreview || phase == .loadingRoute) {
            await calculateRoute(for: dest, mode: mode, isReroute: false)
        }
    }

    func calculateRoute(for place: DestinationPlace, mode: TravelMode, isReroute: Bool) async {
        // Fallback to HCMC center if simulator has no GPS fix yet
        let origin = locationService.currentLocation?.coordinate
            ?? CLLocationCoordinate2D(latitude: 10.776889, longitude: 106.700806)

        errorMessage = nil
        phase = isReroute ? .rerouting : .loadingRoute

        do {
            let route: NavRoute
            do {
                route = try await valhallaService.fetchRoute(
                    origin: origin,
                    destination: place.coordinate,
                    destinationName: place.name,
                    mode: mode,
                    avoidHighwaysForMotorbike: settings.avoidHighwaysForMotorbike,
                    language: settings.language,
                    stadiaApiKey: settings.stadiaApiKey
                )
            } catch {
                // Automatic seamless fallback to Apple MKDirections
                route = try await appleService.fetchRoute(
                    origin: origin,
                    destination: place.coordinate,
                    destinationName: place.name,
                    mode: mode,
                    language: settings.language
                )
            }

            activeRoute = route
            lastMatchedSegmentIndex = 0
            currentLegIndex = 0
            offRouteStartDate = nil
            bandSync.resetTracking()

            remainingDistanceMeters = route.totalDistanceMeters
            etaSeconds = route.totalDurationSeconds
            updateUpcomingSteps(forLeg: 0, route: route, distAlong: 0)

            if isReroute {
                phase = .navigating
                bandSync.pushImmediateTurnAlert(
                    step: upcomingStep,
                    distanceMeters: distanceToNextTurnMeters,
                    remainingMeters: remainingDistanceMeters,
                    etaSeconds: etaSeconds,
                    settings: settings
                )
            } else {
                phase = .routePreview
            }
        } catch {
            errorMessage = error.localizedDescription
            phase = isReroute ? .navigating : .idle
        }
    }

    func startNavigation(simulate: Bool) {
        guard let route = activeRoute else { return }
        phase = .navigating
        lastMatchedSegmentIndex = 0
        currentLegIndex = 0
        offRouteStartDate = nil
        bandSync.resetTracking()

        if settings.keepScreenAwake {
            UIApplication.shared.isIdleTimerDisabled = true
        }

        if !settings.watchBridgeURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            watchStream.connect(urlString: settings.watchBridgeURL)
        }

        updateUpcomingSteps(forLeg: 0, route: route, distAlong: 0)
        // Push initial direction immediately upon starting navigation
        bandSync.pushImmediateTurnAlert(
            step: upcomingStep,
            distanceMeters: distanceToNextTurnMeters,
            remainingMeters: remainingDistanceMeters,
            etaSeconds: etaSeconds,
            settings: settings
        )

        if simulate {
            locationService.startSimulation(route: route, speedKmh: 35.0)
        } else {
            locationService.startUpdating()
        }
    }

    func stopNavigation() {
        if locationService.isSimulating {
            locationService.stopSimulation()
        }
        UIApplication.shared.isIdleTimerDisabled = false
        watchStream.sendEndSession()
        bandSync.resetTracking()

        phase = .idle
        activeRoute = nil
        selectedDestination = nil
        snappedCoordinate = nil
        upcomingStep = nil
        followingStep = nil
        distanceToNextTurnMeters = 0
        remainingDistanceMeters = 0
        etaSeconds = 0
        lastMatchedSegmentIndex = nil
        offRouteStartDate = nil
    }

    func cancelPreview() {
        phase = .idle
        activeRoute = nil
        selectedDestination = nil
    }

    func resendCurrentInstructionToBand() {
        guard phase == .navigating || phase == .rerouting else { return }
        bandSync.pushImmediateTurnAlert(
            step: upcomingStep,
            distanceMeters: distanceToNextTurnMeters,
            remainingMeters: remainingDistanceMeters,
            etaSeconds: etaSeconds,
            settings: settings,
            force: true
        )
    }

    // MARK: - Core High-Accuracy Navigation Loop

    private func handleLocationUpdate(_ location: CLLocation) {
        let rawKmh = max(0, Int((max(0, location.speed) * 3.6).rounded()))
        currentSpeedKmh = settings.calibratedSpeed(rawGpsKmh: rawKmh)

        guard phase == .navigating, let route = activeRoute else { return }

        // Filter out noisy GPS fixes when real riding
        if !locationService.isSimulating && location.horizontalAccuracy > 40.0 {
            return
        }

        let validCourse: CLLocationDirection? = (location.course >= 0 && location.speed > 1.2) ? location.course : nil

        guard let match = MapMatcher.match(
            coordinate: location.coordinate,
            course: validCourse,
            route: route,
            hintSegmentIndex: lastMatchedSegmentIndex
        ) else { return }

        snappedCoordinate = match.snappedCoordinate
        roadBearingDeg = match.roadBearingDeg
        crossTrackErrorMeters = match.crossTrackErrorMeters
        lastMatchedSegmentIndex = match.segmentIndex

        // 1. Check Off-Route (> 35m continuously for 3 seconds) -> Auto-Reroute
        if !locationService.isSimulating && match.crossTrackErrorMeters > 35.0 {
            if offRouteStartDate == nil {
                offRouteStartDate = Date()
            } else if let start = offRouteStartDate,
                      Date().timeIntervalSince(start) >= 3.0,
                      Date().timeIntervalSince(lastRerouteDate) >= 8.0,
                      let dest = selectedDestination {
                lastRerouteDate = Date()
                offRouteStartDate = nil
                Task {
                    await self.calculateRoute(for: dest, mode: self.selectedMode, isReroute: true)
                }
                return
            }
        } else {
            offRouteStartDate = nil
        }

        // 2. Remaining distance & ETA
        remainingDistanceMeters = max(0, route.totalDistanceMeters - match.distanceAlongRoute)
        let ratio = route.totalDistanceMeters > 0 ? (remainingDistanceMeters / route.totalDistanceMeters) : 0
        etaSeconds = max(15, route.totalDurationSeconds * ratio)

        // 3. Arrival Detection (<= 25m to destination)
        if remainingDistanceMeters <= 25.0 {
            phase = .arrived
            distanceToNextTurnMeters = 0
            bandSync.pushArrivalNotification(destinationName: route.destinationName, settings: settings)
            sendLiveWatchStream(route: route, match: match, state: "arrived", alertLevel: 4, force: true)
            if locationService.isSimulating {
                locationService.isSimulationPaused = true
            }
            return
        }

        // 4. Identify active leg and UPCOMING maneuver step along polyline
        let legIndex = findCurrentLegIndex(segmentIndex: match.segmentIndex, steps: route.steps)
        let didAdvanceStep = (legIndex > currentLegIndex)
        currentLegIndex = legIndex

        updateUpcomingSteps(forLeg: legIndex, route: route, distAlong: match.distanceAlongRoute)

        // 5. Trigger Mi Band 9 Pro ANCS notification at precise distance thresholds (300m -> 100m -> 25m + post-turn)
        let triggeredAlertLevel = bandSync.evaluateAndSyncTurn(
            step: upcomingStep,
            distanceMeters: distanceToNextTurnMeters,
            remainingMeters: remainingDistanceMeters,
            etaSeconds: etaSeconds,
            didAdvanceStep: didAdvanceStep,
            settings: settings
        )
        if triggeredAlertLevel > 0 {
            lastAlertLevelForStream = triggeredAlertLevel
        }

        // 6. Stream live 1Hz Mini-Map + maneuver JSON to Watch Bridge / Vela .rpk
        sendLiveWatchStream(
            route: route,
            match: match,
            state: "navigating",
            alertLevel: triggeredAlertLevel,
            force: triggeredAlertLevel > 0
        )
    }

    private func findCurrentLegIndex(segmentIndex: Int, steps: [RouteStep]) -> Int {
        guard steps.count > 1 else { return 0 }
        // Keep monotonic progression unless user jumps significantly
        for i in 0..<(steps.count - 1) {
            if segmentIndex >= steps[i].beginShapeIndex && segmentIndex <= steps[i].endShapeIndex {
                return i
            }
        }
        // Fallback: latest step whose beginShapeIndex <= segmentIndex
        var candidate = 0
        for i in 0..<(steps.count - 1) {
            if steps[i].beginShapeIndex <= segmentIndex {
                candidate = i
            }
        }
        return candidate
    }

    private func updateUpcomingSteps(forLeg legIndex: Int, route: NavRoute, distAlong: Double) {
        guard !route.steps.isEmpty else {
            upcomingStep = nil
            followingStep = nil
            distanceToNextTurnMeters = 0
            return
        }

        // Upcoming maneuver is steps[legIndex + 1] (at the end of current leg)
        let nextIdx = min(legIndex + 1, route.steps.count - 1)
        let nextStep = route.steps[nextIdx]
        upcomingStep = nextStep
        followingStep = (nextIdx + 1 < route.steps.count) ? route.steps[nextIdx + 1] : nil

        let turnShapeIdx = min(max(0, nextStep.beginShapeIndex), route.cumulativeDistances.count - 1)
        let turnCumDist = route.cumulativeDistances[turnShapeIdx]
        distanceToNextTurnMeters = max(0, turnCumDist - distAlong)
    }

    private func sendLiveWatchStream(
        route: NavRoute,
        match: MapMatchResult,
        state: String,
        alertLevel: Int,
        force: Bool
    ) {
        let now = Date()
        if !force && now.timeIntervalSince(lastStreamSentDate) < 0.85 {
            return
        }
        lastStreamSentDate = now

        let step = upcomingStep
        let icon = step?.icon ?? .straight
        let miniMap = MapMatcher.extractLocalMiniMap(route: route, match: match)

        var turnPoint: WatchMiniMapPoint? = nil
        if let s = step, s.beginShapeIndex < route.coordinates.count {
            turnPoint = MapMatcher.localMetersOffset(
                from: match.snappedCoordinate,
                to: route.coordinates[s.beginShapeIndex]
            )
        }

        let currentClock = Self.clockFormatter.string(from: now)
        let etaClock = Self.clockFormatter.string(from: now.addingTimeInterval(etaSeconds))
        let simCameraDist: Int? = (settings.showCameraAlerts && locationService.isSimulating && distanceToNextTurnMeters > 80)
            ? min(450, Int(distanceToNextTurnMeters.rounded()) + 180)
            : nil

        let payload = WatchNavPayload(
            type: "nav_update",
            timestamp: Int64(now.timeIntervalSince1970 * 1000),
            connected: true,
            state: state,
            icon: icon.rawValue,
            arrow: icon.arrowSymbol,
            actionText: icon.shortAction(lang: settings.language),
            streetName: step?.streetName ?? route.destinationName,
            nextTurnDistanceMeters: Int(distanceToNextTurnMeters.rounded()),
            remainingDistanceMeters: Int(remainingDistanceMeters.rounded()),
            etaSeconds: Int(etaSeconds.rounded()),
            etaClockText: etaClock,
            currentTimeText: currentClock,
            speedKmh: currentSpeedKmh,
            speedLimitKmh: settings.defaultSpeedLimitKmh,
            showSpeedAndLimit: settings.showSpeedAndLimit,
            showCameraAlerts: settings.showCameraAlerts,
            cameraDistanceMeters: simCameraDist,
            latitude: match.snappedCoordinate.latitude,
            longitude: match.snappedCoordinate.longitude,
            headingDeg: match.roadBearingDeg,
            alertLevel: alertLevel,
            nextStepArrow: followingStep?.icon.arrowSymbol,
            nextStepAction: followingStep?.icon.shortAction(lang: settings.language),
            miniMapPoints: miniMap,
            nextTurnPoint: turnPoint
        )

        watchStream.send(payload: payload)
    }
}
