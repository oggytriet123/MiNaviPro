import SwiftUI
import MapKit
import UIKit

struct MapHomeView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var locationService: LocationService
    @EnvironmentObject private var bandSync: BandSyncManager
    @EnvironmentObject private var engine: NavigationEngine

    @Binding var showBandSheet: Bool
    @Binding var showSettingsSheet: Bool

    @StateObject private var searchService = SearchCompleterService()
    @State private var cameraPosition: MapCameraPosition = .userLocation(fallback: .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 10.776889, longitude: 106.700806),
            span: MKCoordinateSpan(latitudeDelta: 0.04, longitudeDelta: 0.04)
        )
    ))
    @State private var didTriggerLongPress: Bool = false
    @FocusState private var searchFieldFocused: Bool

    var body: some View {
        ZStack {
            // MARK: - Interactive MapKit with Long-Press Pin Drop
            MapReader { proxy in
                Map(position: $cameraPosition) {
                    UserAnnotation()

                    if let dest = engine.selectedDestination {
                        Marker(dest.name, systemImage: "flag.checkered", coordinate: dest.coordinate)
                            .tint(.red)
                    }

                    if let route = engine.activeRoute, route.coordinates.count >= 2 {
                        MapPolyline(coordinates: route.coordinates)
                            .stroke(Color.cyan, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                    }
                }
                .mapStyle(.standard(elevation: .realistic))
                .mapControls {
                    MapCompass()
                }
                .simultaneousGesture(
                    LongPressGesture(minimumDuration: 0.55)
                        .sequenced(before: DragGesture(minimumDistance: 0))
                        .onChanged { value in
                            if case .second(true, let drag) = value,
                               let point = drag?.startLocation,
                               !didTriggerLongPress {
                                didTriggerLongPress = true
                                if let coord = proxy.convert(point, from: .local) {
                                    handleMapLongPress(at: coord)
                                }
                            }
                        }
                        .onEnded { _ in
                            didTriggerLongPress = false
                        }
                )
            }
            .ignoresSafeArea()

            // MARK: - Top Overlay (Search + Band Status + Travel Mode)
            VStack(spacing: 10) {
                topSearchBar

                if !searchService.results.isEmpty && searchFieldFocused {
                    searchResultsDropdown
                } else {
                    statusAndModeBar
                }

                if let err = engine.errorMessage {
                    errorBanner(err)
                }

                Spacer()

                // Bottom Overlay: Recenter button + Route Preview Card
                HStack {
                    Spacer()
                    Button {
                        recenterToUser()
                    } label: {
                        Image(systemName: "location.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .frame(width: 44, height: 44)
                            .background(.ultraThinMaterial, in: Circle())
                            .shadow(radius: 4)
                    }
                }
                .padding(.horizontal, 16)

                if engine.phase == .loadingRoute {
                    loadingRouteCard
                } else if engine.phase == .routePreview, let route = engine.activeRoute {
                    routePreviewCard(route: route)
                } else {
                    longPressHintPill
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
        .onChange(of: engine.activeRoute?.id) { _, _ in
            if let route = engine.activeRoute {
                fitCamera(to: route)
            }
        }
        .onAppear {
            if let coord = locationService.currentLocation?.coordinate {
                searchService.updateRegion(center: coord)
            }
        }
    }

    // MARK: - Subviews

    private var topSearchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField(L10n.searchPlaceholder(settings.language), text: $searchService.queryFragment)
                .focused($searchFieldFocused)
                .submitLabel(.search)
                .onSubmit {
                    performDirectSearch()
                }

            if !searchService.queryFragment.isEmpty {
                Button {
                    searchService.queryFragment = ""
                    searchService.results = []
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
            }

            Button {
                showSettingsSheet = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .foregroundStyle(.primary)
                    .padding(6)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
        .padding(.horizontal, 16)
    }

    private var searchResultsDropdown: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(searchService.results, id: \.self) { completion in
                    Button {
                        searchFieldFocused = false
                        Task {
                            if let place = await searchService.resolve(completion: completion) {
                                searchService.queryFragment = place.name
                                searchService.results = []
                                await engine.selectDestination(place)
                            }
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "mappin.circle.fill")
                                .font(.title3)
                                .foregroundStyle(.red)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(completion.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                if !completion.subtitle.isEmpty {
                                    Text(completion.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }
                    Divider().padding(.leading, 46)
                }
            }
        }
        .frame(maxHeight: 280)
        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(radius: 10)
        .padding(.horizontal, 16)
    }

    private var statusAndModeBar: some View {
        HStack(spacing: 8) {
            Button {
                showBandSheet = true
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(bandSync.isReadyToSync ? Color.green : Color.orange)
                        .frame(width: 9, height: 9)
                    Text(bandSync.isReadyToSync
                         ? L10n.bandConnected(settings.language)
                         : L10n.bandNotReady(settings.language))
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.ultraThickMaterial, in: Capsule())
                .shadow(radius: 3)
            }
            .buttonStyle(.plain)

            Spacer()

            HStack(spacing: 4) {
                ForEach(TravelMode.allCases) { mode in
                    Button {
                        Task {
                            await engine.changeTravelMode(mode)
                        }
                    } label: {
                        Image(systemName: mode.systemImage)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(engine.selectedMode == mode ? .white : .primary)
                            .frame(width: 32, height: 28)
                            .background(
                                engine.selectedMode == mode ? Color.blue : Color.clear,
                                in: Capsule()
                            )
                    }
                }
            }
            .padding(3)
            .background(.ultraThickMaterial, in: Capsule())
            .shadow(radius: 3)
        }
        .padding(.horizontal, 16)
    }

    private var longPressHintPill: some View {
        Text(L10n.text(
            "Mẹo: Chạm giữ lên bản đồ để ghim điểm đến nhanh",
            "Tip: Long-press anywhere on map to pin destination",
            lang: settings.language
        ))
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: Capsule())
    }

    private var loadingRouteCard: some View {
        HStack(spacing: 12) {
            ProgressView()
            Text(L10n.calculatingRoute(settings.language))
                .font(.subheadline.weight(.medium))
            Spacer()
        }
        .padding(16)
        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.horizontal, 16)
    }

    private func routePreviewCard(route: NavRoute) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(route.destinationName)
                        .font(.headline)
                        .lineLimit(2)

                    HStack(spacing: 8) {
                        Label(L10n.shortDuration(route.totalDurationSeconds, lang: settings.language), systemImage: "clock.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.blue)

                        Text("•")
                            .foregroundStyle(.secondary)

                        Text(L10n.distanceFormat(route.totalDistanceMeters))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)

                        Text("•")
                            .foregroundStyle(.secondary)

                        Text("\(route.source.rawValue) (\(route.travelMode.title(lang: settings.language)))")
                            .font(.caption)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.blue.opacity(0.15), in: Capsule())
                    }
                }
                Spacer()
                Button {
                    engine.cancelPreview()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            }

            if !bandSync.isReadyToSync && settings.requireConfirmedBandConnection {
                Button {
                    showBandSheet = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "applewatch.radiowaves.left.and.right")
                            .foregroundStyle(.orange)
                        Text(L10n.text(
                            "Chưa xác nhận kết nối Mi Band 9 Pro — Nhấn để kết nối trước khi đi",
                            "Mi Band 9 Pro not confirmed — Tap to connect before riding",
                            lang: settings.language
                        ))
                        .font(.caption.weight(.medium))
                        .multilineTextAlignment(.leading)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                    }
                    .padding(10)
                    .background(Color.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 10) {
                Button {
                    engine.startNavigation(simulate: false)
                } label: {
                    Label(L10n.startNavigation(settings.language), systemImage: "location.north.fill")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(Color.blue, in: RoundedRectangle(cornerRadius: 14))
                        .foregroundStyle(.white)
                }

                Button {
                    engine.startNavigation(simulate: true)
                } label: {
                    Label(L10n.text("Test GPS", "Test GPS", lang: settings.language), systemImage: "play.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 13)
                        .background(Color.secondary.opacity(0.2), in: RoundedRectangle(cornerRadius: 14))
                        .foregroundStyle(.primary)
                }
            }
        }
        .padding(16)
        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
        .padding(.horizontal, 16)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
            Text(message)
                .font(.caption)
                .lineLimit(2)
            Spacer()
            Button {
                engine.errorMessage = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.caption)
            }
        }
        .padding(10)
        .background(Color.red.opacity(0.85), in: RoundedRectangle(cornerRadius: 12))
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
    }

    // MARK: - Actions

    private func handleMapLongPress(at coord: CLLocationCoordinate2D) {
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        searchFieldFocused = false
        Task {
            let place = await searchService.reverseGeocode(coordinate: coord, lang: settings.language)
            searchService.queryFragment = place.name
            await engine.selectDestination(place)
        }
    }

    private func performDirectSearch() {
        searchFieldFocused = false
        let query = searchService.queryFragment
        Task {
            if let place = await searchService.searchDirect(query: query, near: locationService.currentLocation?.coordinate) {
                searchService.results = []
                await engine.selectDestination(place)
            }
        }
    }

    private func recenterToUser() {
        if let coord = locationService.currentLocation?.coordinate {
            withAnimation {
                cameraPosition = .region(
                    MKCoordinateRegion(
                        center: coord,
                        span: MKCoordinateSpan(latitudeDelta: 0.015, longitudeDelta: 0.015)
                    )
                )
            }
        }
    }

    private func fitCamera(to route: NavRoute) {
        guard !route.coordinates.isEmpty else { return }
        let lats = route.coordinates.map(\.latitude)
        let lons = route.coordinates.map(\.longitude)
        guard let minLat = lats.min(), let maxLat = lats.max(),
              let minLon = lons.min(), let maxLon = lons.max() else { return }
        let center = CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: (minLon + maxLon) / 2)
        let span = MKCoordinateSpan(
            latitudeDelta: max(0.01, (maxLat - minLat) * 1.45),
            longitudeDelta: max(0.01, (maxLon - minLon) * 1.45)
        )
        withAnimation {
            cameraPosition = .region(MKCoordinateRegion(center: center, span: span))
        }
    }
}
