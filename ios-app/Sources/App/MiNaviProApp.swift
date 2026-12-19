import SwiftUI

@main
struct MiNaviProApp: App {
    @StateObject private var settings: AppSettings
    @StateObject private var locationService: LocationService
    @StateObject private var bandSync: BandSyncManager
    @StateObject private var watchStream: WatchStreamClient
    @StateObject private var navigationEngine: NavigationEngine

    init() {
        let appSettings = AppSettings()
        let loc = LocationService()
        let band = BandSyncManager()
        let stream = WatchStreamClient()
        let engine = NavigationEngine(
            locationService: loc,
            bandSync: band,
            watchStream: stream,
            settings: appSettings
        )
        _settings = StateObject(wrappedValue: appSettings)
        _locationService = StateObject(wrappedValue: loc)
        _bandSync = StateObject(wrappedValue: band)
        _watchStream = StateObject(wrappedValue: stream)
        _navigationEngine = StateObject(wrappedValue: engine)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(settings)
                .environmentObject(locationService)
                .environmentObject(bandSync)
                .environmentObject(watchStream)
                .environmentObject(navigationEngine)
                .preferredColorScheme(effectiveColorScheme)
                .onAppear {
                    locationService.requestPermissions()
                    bandSync.refreshNotificationStatus()
                }
        }
    }

    private var effectiveColorScheme: ColorScheme? {
        let isNavigating = (navigationEngine.phase == .navigating || navigationEngine.phase == .rerouting)
        if isNavigating && settings.preferDarkDuringNavigation {
            return .dark
        }
        return nil // Automatically follows iOS system Light / Dark mode
    }
}
