import Foundation
import CoreLocation

enum RoutingError: LocalizedError {
    case invalidURL
    case httpError(Int)
    case emptyRoute
    case decodeFailed

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid routing server URL"
        case .httpError(let code): return "Routing server returned HTTP \(code)"
        case .emptyRoute: return "No route found"
        case .decodeFailed: return "Failed to parse route response"
        }
    }
}

final class ValhallaRoutingService {
    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 18
        self.session = URLSession(configuration: config)
    }

    func fetchRoute(
        origin: CLLocationCoordinate2D,
        destination: CLLocationCoordinate2D,
        destinationName: String,
        mode: TravelMode,
        avoidHighwaysForMotorbike: Bool,
        language: AppLanguage,
        stadiaApiKey: String
    ) async throws -> NavRoute {
        let trimmedKey = stadiaApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let endpointString: String
        if !trimmedKey.isEmpty {
            endpointString = "https://api.stadiamaps.com/route/v1?api_key=\(trimmedKey)"
        } else {
            endpointString = "https://valhalla1.openstreetmap.de/route"
        }

        guard let url = URL(string: endpointString) else {
            throw RoutingError.invalidURL
        }

        var costingOptions: [String: Any] = [:]
        if mode == .motorcycle {
            costingOptions["motorcycle"] = [
                "use_highways": avoidHighwaysForMotorbike ? 0.0 : 0.8,
                "use_tolls": 0.2,
                "use_trails": 0.15
            ]
        } else if mode == .car {
            costingOptions["auto"] = [
                "use_highways": 1.0
            ]
        }

        var payload: [String: Any] = [
            "locations": [
                ["lat": origin.latitude, "lon": origin.longitude, "type": "break"],
                ["lat": destination.latitude, "lon": destination.longitude, "type": "break"]
            ],
            "costing": mode.valhallaCosting,
            "directions_options": [
                "units": "kilometers",
                "language": language.valhallaLanguageCode
            ]
        ]
        if !costingOptions.isEmpty {
            payload["costing_options"] = costingOptions
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("MiNaviPro-iOS/1.0", forHTTPHeaderField: "User-Agent")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw RoutingError.httpError(http.statusCode)
        }

        let decoded = try JSONDecoder().decode(ValhallaResponse.self, from: data)
        guard let leg = decoded.trip.legs.first else {
            throw RoutingError.emptyRoute
        }

        let coordinates = Polyline6Decoder.decode(leg.shape)
        guard coordinates.count >= 2 else {
            throw RoutingError.emptyRoute
        }

        let cumulative = NavRoute.buildCumulativeDistances(for: coordinates)
        let steps: [RouteStep] = leg.maneuvers.enumerated().map { idx, m in
            let primaryStreet = m.streetNames?.first?.trimmingCharacters(in: .whitespacesAndNewlines)
            let street: String
            if let s = primaryStreet, !s.isEmpty {
                street = s
            } else {
                street = m.instruction
            }
            let beginIdx = min(max(0, m.beginShapeIndex), coordinates.count - 1)
            let endIdx = min(max(beginIdx, m.endShapeIndex), coordinates.count - 1)
            return RouteStep(
                id: idx,
                instruction: m.instruction,
                streetName: street,
                icon: ManeuverIcon.fromValhallaType(m.type),
                distanceMeters: m.length * 1000.0,
                durationSeconds: m.time,
                beginShapeIndex: beginIdx,
                endShapeIndex: endIdx
            )
        }

        let totalDist = cumulative.last ?? (leg.summary.length * 1000.0)
        return NavRoute(
            source: .valhalla,
            travelMode: mode,
            destinationName: destinationName,
            coordinates: coordinates,
            cumulativeDistances: cumulative,
            steps: steps,
            totalDistanceMeters: totalDist,
            totalDurationSeconds: leg.summary.time
        )
    }
}

// MARK: - Valhalla DTOs

private struct ValhallaResponse: Decodable {
    let trip: ValhallaTrip
}

private struct ValhallaTrip: Decodable {
    let legs: [ValhallaLeg]
}

private struct ValhallaLeg: Decodable {
    let shape: String
    let summary: ValhallaSummary
    let maneuvers: [ValhallaManeuver]
}

private struct ValhallaSummary: Decodable {
    let length: Double
    let time: Double
}

private struct ValhallaManeuver: Decodable {
    let type: Int
    let instruction: String
    let streetNames: [String]?
    let length: Double
    let time: Double
    let beginShapeIndex: Int
    let endShapeIndex: Int

    enum CodingKeys: String, CodingKey {
        case type
        case instruction
        case streetNames = "street_names"
        case length
        case time
        case beginShapeIndex = "begin_shape_index"
        case endShapeIndex = "end_shape_index"
    }
}

// MARK: - Polyline6 Decoder (Valhalla uses 1e6 precision)

enum Polyline6Decoder {
    static func decode(_ encoded: String) -> [CLLocationCoordinate2D] {
        var coordinates: [CLLocationCoordinate2D] = []
        let bytes = Array(encoded.utf8)
        var index = 0
        var lat = 0
        var lon = 0

        while index < bytes.count {
            var shift = 0
            var result = 0
            var byte = 0
            repeat {
                guard index < bytes.count else { break }
                byte = Int(bytes[index]) - 63
                index += 1
                result |= (byte & 0x1F) << shift
                shift += 5
            } while byte >= 0x20

            let dLat = (result & 1) != 0 ? ~(result >> 1) : (result >> 1)
            lat += dLat

            shift = 0
            result = 0
            byte = 0
            repeat {
                guard index < bytes.count else { break }
                byte = Int(bytes[index]) - 63
                index += 1
                result |= (byte & 0x1F) << shift
                shift += 5
            } while byte >= 0x20

            let dLon = (result & 1) != 0 ? ~(result >> 1) : (result >> 1)
            lon += dLon

            coordinates.append(
                CLLocationCoordinate2D(
                    latitude: Double(lat) / 1_000_000.0,
                    longitude: Double(lon) / 1_000_000.0
                )
            )
        }
        return coordinates
    }
}
