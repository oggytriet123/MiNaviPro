import SwiftUI
import MapKit
import UIKit

struct ActiveNavigationView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var locationService: LocationService
    @EnvironmentObject private var bandSync: BandSyncManager
    @EnvironmentObject private var watchStream: WatchStreamClient
    @EnvironmentObject private var engine: NavigationEngine

    @Binding var showBandSheet: Bool
    @Binding var showSettingsSheet: Bool

    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var isFollowingCamera: Bool = true
    @State private var showResendToast: Bool = false

    private static let etaTimeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm"
        return df
    }()

    var body: some View {
        ZStack {
            // MARK: - 3D Heading-Up Map
            Map(position: $cameraPosition) {
                if let route = engine.activeRoute, route.coordinates.count >= 2 {
                    MapPolyline(coordinates: route.coordinates)
                        .stroke(Color.cyan, style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
                }

                if let dest = engine.selectedDestination {
                    Marker(dest.name, systemImage: "flag.checkered", coordinate: dest.coordinate)
                        .tint(.red)
                }

                if let snapped = engine.snappedCoordinate ?? locationService.currentLocation?.coordinate {
                    Annotation("", coordinate: snapped) {
                        ZStack {
                            Circle()
                                .fill(Color.blue.opacity(0.25))
                                .frame(width: 42, height: 42)
                            Circle()
                                .fill(Color.white)
                                .frame(width: 24, height: 24)
                                .shadow(radius: 3)
                            Image(systemName: "location.north.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.blue)
                        }
                    }
                }
            }
            .mapStyle(.standard(elevation: .realistic))
            .simultaneousGesture(
                DragGesture(minimumDistance: 12).onChanged { _ in
                    isFollowingCamera = false
                }
            )
            .ignoresSafeArea()

            // MARK: - HUD Overlay (Google Maps / G Navigation Style)
            VStack(spacing: 10) {
                topManeuverBanner

                if showResendToast {
                    Text(L10n.text(
                        "Đã gửi lại hướng dẫn lên Mi Band 9 Pro",
                        "Resent turn alert to Mi Band 9 Pro",
                        lang: settings.language
                    ))
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.green.opacity(0.92), in: Capsule())
                    .foregroundStyle(.white)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                Spacer()

                if locationService.isSimulating {
                    simulationControlBar
                }

                // Bottom-left: Speed + Mi Band Status | Bottom-right: 1-tap Resend + Recenter
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        speedometerBadge
                        bandStatusPill
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 10) {
                        if !isFollowingCamera {
                            Button {
                                isFollowingCamera = true
                                updateCamera3D()
                            } label: {
                                Label(
                                    L10n.text("Về giữa", "Recenter", lang: settings.language),
                                    systemImage: "location.north.fill"
                                )
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(.ultraThickMaterial, in: Capsule())
                                .shadow(radius: 4)
                            }
                        }

                        // 1-Tap Resend to Mi Band 9 Pro
                        Button {
                            let haptic = UIImpactFeedbackGenerator(style: .medium)
                            haptic.impactOccurred()
                            engine.resendCurrentInstructionToBand()
                            withAnimation {
                                showResendToast = true
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                                withAnimation {
                                    showResendToast = false
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "applewatch.radiowaves.left.and.right")
                                    .font(.system(size: 16, weight: .bold))
                                Text(L10n.resendToBand(settings.language))
                                    .font(.caption.weight(.bold))
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(Color.blue, in: Capsule())
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
                        }
                    }
                }
                .padding(.horizontal, 16)

                bottomETABar
            }
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
        .onAppear {
            updateCamera3D()
        }
        .onChange(of: engine.snappedCoordinate?.latitude) { _, _ in
            if isFollowingCamera {
                updateCamera3D()
            }
        }
        .onChange(of: engine.snappedCoordinate?.longitude) { _, _ in
            if isFollowingCamera {
                updateCamera3D()
            }
        }
    }

    // MARK: - Top Maneuver Banner

    private var topManeuverBanner: some View {
        VStack(spacing: 0) {
            if engine.phase == .arrived {
                HStack(spacing: 14) {
                    Image(systemName: "flag.checkered.circle.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(.green)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.arrivedTitle(settings.language))
                            .font(.title2.weight(.bold))
                        Text(engine.activeRoute?.destinationName ?? L10n.arrivedSubtitle(settings.language))
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.85))
                            .lineLimit(2)
                    }
                    Spacer()
                }
                .padding(18)
                .background(Color(red: 0.06, green: 0.30, blue: 0.22))
                .foregroundStyle(.white)
            } else if engine.phase == .rerouting {
                HStack(spacing: 12) {
                    ProgressView().tint(.white)
                    Text(L10n.rerouting(settings.language))
                        .font(.headline)
                    Spacer()
                }
                .padding(18)
                .background(Color.orange)
                .foregroundStyle(.white)
            } else {
                let step = engine.upcomingStep
                let icon = step?.icon ?? .straight

                HStack(spacing: 16) {
                    Image(systemName: icon.sfSymbol)
                        .font(.system(size: 40, weight: .bold))
                        .frame(width: 56, height: 56)
                        .background(Color.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))

                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.distanceFormat(engine.distanceToNextTurnMeters))
                            .font(.system(size: 32, weight: .heavy, design: .rounded))
                            .monospacedDigit()

                        Text(step?.streetName ?? icon.shortAction(lang: settings.language))
                            .font(.headline)
                            .lineLimit(2)
                    }

                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .background(Color(red: 0.04, green: 0.36, blue: 0.26))
                .foregroundStyle(.white)

                if let next = engine.followingStep {
                    HStack(spacing: 8) {
                        Text(L10n.text("Tiếp theo:", "Then:", lang: settings.language))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.75))
                        Image(systemName: next.icon.sfSymbol)
                            .font(.caption.weight(.bold))
                        Text(next.icon.shortAction(lang: settings.language))
                            .font(.caption.weight(.bold))
                        Spacer()
                        if engine.crossTrackErrorMeters > 15 {
                            Text("±\(Int(engine.crossTrackErrorMeters))m")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.yellow)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 7)
                    .background(Color(red: 0.02, green: 0.24, blue: 0.17))
                    .foregroundStyle(.white)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
        .padding(.horizontal, 14)
    }

    private var speedometerBadge: some View {
        let isOverspeed = engine.currentSpeedKmh > settings.defaultSpeedLimitKmh
        return HStack(spacing: 8) {
            if settings.showSpeedAndLimit {
                Circle()
                    .fill(.white)
                    .frame(width: 48, height: 48)
                    .overlay(Circle().stroke(Color.red, lineWidth: 5))
                    .overlay(
                        Text("\(settings.defaultSpeedLimitKmh)")
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .foregroundStyle(.black)
                    )
                    .shadow(radius: 4)
            }

            VStack(spacing: -2) {
                Text("\(engine.currentSpeedKmh)")
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                Text("km/h")
                    .font(.system(size: 9.5, weight: .bold))
                    .opacity(0.9)
            }
            .foregroundStyle(.white)
            .frame(width: 56, height: 56)
            .background(isOverspeed ? Color.red : Color(red: 0.12, green: 0.45, blue: 0.92), in: Circle())
            .overlay(Circle().stroke(Color.white.opacity(0.85), lineWidth: 2))
            .shadow(radius: 4)
        }
    }

    private var bandStatusPill: some View {
        Button {
            showBandSheet = true
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(bandSync.isReadyToSync ? Color.green : Color.orange)
                    .frame(width: 8, height: 8)
                Text("Band 9 Pro")
                    .font(.caption2.weight(.bold))
                if watchStream.isConnected {
                    Image(systemName: "map.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.cyan)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.ultraThickMaterial, in: Capsule())
            .shadow(radius: 3)
        }
        .buttonStyle(.plain)
    }

    private var simulationControlBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "waveform.path")
                .foregroundStyle(.cyan)
            Text("TEST GPS")
                .font(.caption2.weight(.heavy))
                .foregroundStyle(.cyan)

            ForEach([20.0, 35.0, 50.0], id: \.self) { speed in
                Button {
                    locationService.simulationSpeedKmh = speed
                } label: {
                    Text("\(Int(speed))")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            locationService.simulationSpeedKmh == speed ? Color.cyan : Color.white.opacity(0.12),
                            in: Capsule()
                        )
                        .foregroundStyle(locationService.simulationSpeedKmh == speed ? .black : .white)
                }
            }

            Button {
                locationService.toggleSimulationPause()
            } label: {
                Image(systemName: locationService.isSimulationPaused ? "play.fill" : "pause.fill")
                    .font(.caption.weight(.bold))
                    .frame(width: 28, height: 28)
                    .background(Color.white.opacity(0.15), in: Circle())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.ultraThickMaterial, in: Capsule())
        .shadow(radius: 4)
    }

    private var bottomETABar: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                let etaClock = Self.etaTimeFormatter.string(from: Date().addingTimeInterval(engine.etaSeconds))
                Text(L10n.shortDuration(engine.etaSeconds, lang: settings.language))
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.green)

                HStack(spacing: 6) {
                    Text(L10n.distanceFormat(engine.remainingDistanceMeters))
                    Text("•")
                    Text(L10n.text("Đến lúc \(etaClock)", "ETA \(etaClock)", lang: settings.language))
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                engine.stopNavigation()
            } label: {
                Text(L10n.stopNavigation(settings.language))
                    .font(.subheadline.weight(.bold))
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .background(Color.red, in: Capsule())
                    .foregroundStyle(.white)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
        .padding(.horizontal, 14)
    }

    private func updateCamera3D() {
        guard let coord = engine.snappedCoordinate ?? locationService.currentLocation?.coordinate else { return }
        let heading = engine.roadBearingDeg > 0 ? engine.roadBearingDeg : locationService.currentHeading
        withAnimation(.easeInOut(duration: 0.45)) {
            cameraPosition = .camera(
                MapCamera(
                    centerCoordinate: coord,
                    distance: 380,
                    heading: heading,
                    pitch: 55
                )
            )
        }
    }
}
