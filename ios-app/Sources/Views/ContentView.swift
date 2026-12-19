import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var engine: NavigationEngine
    @State private var showBandSheet = false
    @State private var showSettingsSheet = false

    var body: some View {
        ZStack {
            if engine.phase == .navigating || engine.phase == .rerouting || engine.phase == .arrived {
                ActiveNavigationView(
                    showBandSheet: $showBandSheet,
                    showSettingsSheet: $showSettingsSheet
                )
                .transition(.opacity)
            } else {
                MapHomeView(
                    showBandSheet: $showBandSheet,
                    showSettingsSheet: $showSettingsSheet
                )
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: engine.phase)
        .sheet(isPresented: $showBandSheet) {
            BandConnectionView()
        }
        .sheet(isPresented: $showSettingsSheet) {
            SettingsView()
        }
    }
}
