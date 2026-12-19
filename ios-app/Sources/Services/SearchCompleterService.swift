import Foundation
import MapKit
import CoreLocation

@MainActor
final class SearchCompleterService: NSObject, ObservableObject {
    @Published var queryFragment: String = "" {
        didSet {
            let trimmed = queryFragment.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                results = []
            } else {
                completer.queryFragment = trimmed
            }
        }
    }
    @Published var results: [MKLocalSearchCompletion] = []
    @Published var isSearching: Bool = false

    private let completer = MKLocalSearchCompleter()
    private let geocoder = CLGeocoder()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    func updateRegion(center: CLLocationCoordinate2D) {
        completer.region = MKCoordinateRegion(
            center: center,
            latitudinalMeters: 30_000,
            longitudinalMeters: 30_000
        )
    }

    func resolve(completion: MKLocalSearchCompletion) async -> DestinationPlace? {
        isSearching = true
        defer { isSearching = false }

        let request = MKLocalSearch.Request(completion: completion)
        let search = MKLocalSearch(request: request)
        do {
            let response = try await search.start()
            guard let item = response.mapItems.first else { return nil }
            let coord = item.placemark.coordinate
            let name = item.name ?? completion.title
            let subtitle = completion.subtitle.isEmpty ? (item.placemark.title ?? "") : completion.subtitle
            return DestinationPlace(name: name, subtitle: subtitle, coordinate: coord)
        } catch {
            return nil
        }
    }

    func searchDirect(query: String, near center: CLLocationCoordinate2D?) async -> DestinationPlace? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        isSearching = true
        defer { isSearching = false }

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = trimmed
        if let center {
            request.region = MKCoordinateRegion(center: center, latitudinalMeters: 35_000, longitudinalMeters: 35_000)
        }
        do {
            let response = try await MKLocalSearch(request: request).start()
            guard let item = response.mapItems.first else { return nil }
            return DestinationPlace(
                name: item.name ?? trimmed,
                subtitle: item.placemark.title ?? "",
                coordinate: item.placemark.coordinate
            )
        } catch {
            return nil
        }
    }

    func reverseGeocode(coordinate: CLLocationCoordinate2D, lang: AppLanguage) async -> DestinationPlace {
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        do {
            let placemarks = try await geocoder.reverseGeocodeLocation(location)
            if let pm = placemarks.first {
                let parts = [pm.subThoroughfare, pm.thoroughfare].compactMap { $0 }.joined(separator: " ")
                let name = !parts.isEmpty ? parts : (pm.name ?? L10n.pinnedLocation(lang))
                let sub = [pm.subLocality, pm.locality].compactMap { $0 }.joined(separator: ", ")
                return DestinationPlace(name: name, subtitle: sub, coordinate: coordinate)
            }
        } catch {
            // Fallback to coordinate label
        }
        let coordText = String(format: "%.5f, %.5f", coordinate.latitude, coordinate.longitude)
        return DestinationPlace(name: L10n.pinnedLocation(lang), subtitle: coordText, coordinate: coordinate)
    }
}

extension SearchCompleterService: MKLocalSearchCompleterDelegate {
    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let newResults = Array(completer.results.prefix(8))
        Task { @MainActor in
            self.results = newResults
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        Task { @MainActor in
            self.results = []
        }
    }
}
