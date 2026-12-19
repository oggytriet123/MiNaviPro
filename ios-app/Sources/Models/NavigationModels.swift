import Foundation
import CoreLocation

enum TravelMode: String, CaseIterable, Identifiable, Codable {
    case motorcycle
    case car
    case walk

    var id: String { rawValue }

    func title(lang: AppLanguage) -> String {
        switch self {
        case .motorcycle: return L10n.text("Xe máy", "Motorbike", lang: lang)
        case .car: return L10n.text("Ô tô", "Car", lang: lang)
        case .walk: return L10n.text("Đi bộ", "Walk", lang: lang)
        }
    }

    var systemImage: String {
        switch self {
        case .motorcycle: return "bicycle"
        case .car: return "car.fill"
        case .walk: return "figure.walk"
        }
    }

    var valhallaCosting: String {
        switch self {
        case .motorcycle: return "motorcycle"
        case .car: return "auto"
        case .walk: return "pedestrian"
        }
    }
}

enum ManeuverIcon: String, Codable {
    case straight
    case slightRight
    case right
    case sharpRight
    case slightLeft
    case left
    case sharpLeft
    case uturnLeft
    case uturnRight
    case roundabout
    case merge
    case arrive
    case depart

    var arrowSymbol: String {
        switch self {
        case .straight, .depart: return "⬆"
        case .slightRight: return "↗"
        case .right: return "↱"
        case .sharpRight: return "↴"
        case .slightLeft: return "↖"
        case .left: return "↰"
        case .sharpLeft: return "↲"
        case .uturnLeft, .uturnRight: return "↶"
        case .roundabout: return "↻"
        case .merge: return "⤤"
        case .arrive: return "🏁"
        }
    }

    var sfSymbol: String {
        switch self {
        case .straight, .depart: return "arrow.up"
        case .slightRight: return "arrow.up.right"
        case .right: return "arrow.turn.up.right"
        case .sharpRight: return "arrow.turn.down.right"
        case .slightLeft: return "arrow.up.left"
        case .left: return "arrow.turn.up.left"
        case .sharpLeft: return "arrow.turn.down.left"
        case .uturnLeft: return "arrow.uturn.left"
        case .uturnRight: return "arrow.uturn.right"
        case .roundabout: return "arrow.triangle.2.circlepath"
        case .merge: return "arrow.merge"
        case .arrive: return "flag.checkered"
        }
    }

    func shortAction(lang: AppLanguage) -> String {
        switch self {
        case .straight, .depart: return L10n.text("Đi thẳng", "Straight", lang: lang)
        case .slightRight: return L10n.text("Chếch phải", "Slight right", lang: lang)
        case .right: return L10n.text("Rẽ phải", "Turn right", lang: lang)
        case .sharpRight: return L10n.text("Rẽ gắt phải", "Sharp right", lang: lang)
        case .slightLeft: return L10n.text("Chếch trái", "Slight left", lang: lang)
        case .left: return L10n.text("Rẽ trái", "Turn left", lang: lang)
        case .sharpLeft: return L10n.text("Rẽ gắt trái", "Sharp left", lang: lang)
        case .uturnLeft, .uturnRight: return L10n.text("Quay đầu", "U-turn", lang: lang)
        case .roundabout: return L10n.text("Vòng xuyến", "Roundabout", lang: lang)
        case .merge: return L10n.text("Nhập làn", "Merge", lang: lang)
        case .arrive: return L10n.text("Đến nơi", "Arrive", lang: lang)
        }
    }

    /// Maps Valhalla maneuver type integer to ManeuverIcon.
    static func fromValhallaType(_ type: Int) -> ManeuverIcon {
        switch type {
        case 1, 2, 3: return .depart
        case 4, 5, 6: return .arrive
        case 7, 8: return .straight
        case 9, 18, 20: return .slightRight
        case 10: return .right
        case 11: return .sharpRight
        case 12: return .uturnRight
        case 13: return .uturnLeft
        case 14: return .sharpLeft
        case 15: return .left
        case 16, 19, 21: return .slightLeft
        case 22, 23, 24, 25: return .merge
        case 26, 27: return .roundabout
        default: return .straight
        }
    }

    /// Best-effort mapping from Apple MKRoute.Step instructions.
    static func fromInstructionText(_ instruction: String) -> ManeuverIcon {
        let lower = instruction.lowercased()
        if lower.contains("đến") || lower.contains("arrive") || lower.contains("destination") {
            return .arrive
        }
        if lower.contains("vòng xuyến") || lower.contains("roundabout") || lower.contains("rotary") {
            return .roundabout
        }
        if lower.contains("quay đầu") || lower.contains("u-turn") {
            return .uturnLeft
        }
        if lower.contains("chếch phải") || lower.contains("slight right") || lower.contains("keep right") {
            return .slightRight
        }
        if lower.contains("rẽ gắt phải") || lower.contains("sharp right") {
            return .sharpRight
        }
        if lower.contains("phải") || lower.contains("right") {
            return .right
        }
        if lower.contains("chếch trái") || lower.contains("slight left") || lower.contains("keep left") {
            return .slightLeft
        }
        if lower.contains("rẽ gắt trái") || lower.contains("sharp left") {
            return .sharpLeft
        }
        if lower.contains("trái") || lower.contains("left") {
            return .left
        }
        return .straight
    }
}

struct RouteStep: Identifiable, Equatable {
    let id: Int
    let instruction: String
    let streetName: String
    let icon: ManeuverIcon
    let distanceMeters: Double
    let durationSeconds: Double
    /// Index into the parent route's polyline coordinates where this step begins.
    let beginShapeIndex: Int
    /// Index into the parent route's polyline coordinates where this step ends.
    let endShapeIndex: Int
}

enum RouteSource: String {
    case valhalla = "Valhalla"
    case appleMapKit = "Apple MapKit"
}

struct NavRoute: Identifiable {
    let id = UUID()
    let source: RouteSource
    let travelMode: TravelMode
    let destinationName: String
    let coordinates: [CLLocationCoordinate2D]
    let cumulativeDistances: [Double]
    let steps: [RouteStep]
    let totalDistanceMeters: Double
    let totalDurationSeconds: Double

    static func buildCumulativeDistances(for coords: [CLLocationCoordinate2D]) -> [Double] {
        guard !coords.isEmpty else { return [] }
        var result: [Double] = [0]
        result.reserveCapacity(coords.count)
        for i in 1..<coords.count {
            let prev = CLLocation(latitude: coords[i - 1].latitude, longitude: coords[i - 1].longitude)
            let curr = CLLocation(latitude: coords[i].latitude, longitude: coords[i].longitude)
            result.append(result[i - 1] + prev.distance(from: curr))
        }
        return result
    }
}

struct DestinationPlace: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let subtitle: String
    let coordinate: CLLocationCoordinate2D

    static func == (lhs: DestinationPlace, rhs: DestinationPlace) -> Bool {
        lhs.id == rhs.id &&
        lhs.name == rhs.name &&
        lhs.coordinate.latitude == rhs.coordinate.latitude &&
        lhs.coordinate.longitude == rhs.coordinate.longitude
    }
}

/// JSON payload sent at 1Hz to Watch Bridge / Xiaomi Vela (.rpk) 336×480 app.
struct WatchMiniMapPoint: Codable {
    /// Local offset in meters relative to snapped vehicle position (East = +x, North = +y)
    let x: Double
    let y: Double
}

struct WatchNavPayload: Codable {
    let type: String // "nav_update" | "nav_end" | "ping"
    let timestamp: Int64
    let connected: Bool
    let state: String // "navigating" | "rerouting" | "arrived" | "idle"
    let icon: String
    let arrow: String
    let actionText: String
    let streetName: String
    let nextTurnDistanceMeters: Int
    let remainingDistanceMeters: Int
    let etaSeconds: Int
    let etaClockText: String
    let currentTimeText: String
    let speedKmh: Int
    let speedLimitKmh: Int
    let showSpeedAndLimit: Bool
    let showCameraAlerts: Bool
    let cameraDistanceMeters: Int?
    let latitude: Double
    let longitude: Double
    let headingDeg: Double
    let alertLevel: Int // 0 = none, 1 = 300m, 2 = 100m, 3 = 25m / turn now, 4 = arrived
    let nextStepArrow: String?
    let nextStepAction: String?
    /// Local road polyline points around the user (meters relative to user) for Canvas Mini-Map
    let miniMapPoints: [WatchMiniMapPoint]
    /// Next maneuver point in local meters (x, y)
    let nextTurnPoint: WatchMiniMapPoint?
}
