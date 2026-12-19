import Foundation
import CoreLocation

struct MapMatchResult {
    let snappedCoordinate: CLLocationCoordinate2D
    let segmentIndex: Int
    let distanceAlongRoute: Double
    let crossTrackErrorMeters: Double
    let roadBearingDeg: Double
}

enum MapMatcher {
    private static let metersPerDegreeLat = 111_320.0

    /// Projects the raw GPS coordinate onto the route polyline using local tangent-plane geometry.
    /// Uses a forward-biased search window first (prevents jumping across overpasses/loops) and heading cost.
    static func match(
        coordinate: CLLocationCoordinate2D,
        course: CLLocationDirection?,
        route: NavRoute,
        hintSegmentIndex: Int?
    ) -> MapMatchResult? {
        let coords = route.coordinates
        guard coords.count >= 2 else { return nil }

        let segmentCount = coords.count - 1

        // 1. Try local search window near previous matched segment
        if let hint = hintSegmentIndex {
            let low = max(0, hint - 4)
            let high = min(segmentCount - 1, hint + 45)
            if let localBest = searchBestSegment(
                coordinate: coordinate,
                course: course,
                route: route,
                range: low...high
            ), localBest.crossTrackErrorMeters <= 45.0 {
                return localBest
            }
        }

        // 2. Fallback: full polyline search
        return searchBestSegment(
            coordinate: coordinate,
            course: course,
            route: route,
            range: 0...(segmentCount - 1)
        )
    }

    private static func searchBestSegment(
        coordinate: CLLocationCoordinate2D,
        course: CLLocationDirection?,
        route: NavRoute,
        range: ClosedRange<Int>
    ) -> MapMatchResult? {
        let coords = route.coordinates
        let cum = route.cumulativeDistances
        let cosLat = cos(coordinate.latitude * .pi / 180.0)
        let metersPerDegLon = metersPerDegreeLat * max(0.01, cosLat)

        var bestResult: MapMatchResult?
        var bestScore = Double.greatestFiniteMagnitude

        for i in range {
            let a = coords[i]
            let b = coords[i + 1]

            let ax = (a.longitude - coordinate.longitude) * metersPerDegLon
            let ay = (a.latitude - coordinate.latitude) * metersPerDegreeLat
            let bx = (b.longitude - coordinate.longitude) * metersPerDegLon
            let by = (b.latitude - coordinate.latitude) * metersPerDegreeLat

            let dx = bx - ax
            let dy = by - ay
            let lenSq = dx * dx + dy * dy

            let t: Double
            if lenSq < 1e-6 {
                t = 0.0
            } else {
                // Project origin (0, 0) onto segment AB
                t = min(1.0, max(0.0, (-ax * dx - ay * dy) / lenSq))
            }

            let px = ax + t * dx
            let py = ay + t * dy
            let crossTrack = hypot(px, py)

            let segBearing = bearingDegrees(from: a, to: b)
            var headingPenalty = 0.0
            if let c = course, c >= 0 {
                let diff = angularDifference(c, segBearing)
                // Penalize snapping to opposite-direction lanes on divided roads
                if diff > 110 {
                    headingPenalty = 18.0
                } else if diff > 60 {
                    headingPenalty = 6.0
                }
            }

            let score = crossTrack + headingPenalty
            if score < bestScore {
                bestScore = score
                let snappedLat = a.latitude + t * (b.latitude - a.latitude)
                let snappedLon = a.longitude + t * (b.longitude - a.longitude)
                let segLength = (i + 1 < cum.count) ? (cum[i + 1] - cum[i]) : hypot(dx, dy)
                let distAlong = (i < cum.count ? cum[i] : 0) + t * segLength

                bestResult = MapMatchResult(
                    snappedCoordinate: CLLocationCoordinate2D(latitude: snappedLat, longitude: snappedLon),
                    segmentIndex: i,
                    distanceAlongRoute: distAlong,
                    crossTrackErrorMeters: crossTrack,
                    roadBearingDeg: segBearing
                )
            }
        }
        return bestResult
    }

    /// Extracts local road polyline offsets (meters East/North from vehicle) for the 336×480 Watch Mini-Map.
    static func extractLocalMiniMap(
        route: NavRoute,
        match: MapMatchResult,
        behindMeters: Double = 45,
        aheadMeters: Double = 280,
        maxPoints: Int = 36
    ) -> [WatchMiniMapPoint] {
        let coords = route.coordinates
        let cum = route.cumulativeDistances
        guard coords.count >= 2, cum.count == coords.count else { return [] }

        let minDist = max(0, match.distanceAlongRoute - behindMeters)
        let maxDist = min(route.totalDistanceMeters, match.distanceAlongRoute + aheadMeters)

        var selected: [CLLocationCoordinate2D] = []
        for i in 0..<coords.count {
            if cum[i] >= minDist && cum[i] <= maxDist {
                selected.append(coords[i])
            } else if cum[i] > maxDist {
                selected.append(coords[i])
                break
            }
        }

        if selected.isEmpty {
            let start = max(0, match.segmentIndex)
            let end = min(coords.count - 1, match.segmentIndex + 10)
            selected = Array(coords[start...end])
        }

        // Downsample smoothly if exceeding maxPoints (keeps payload compact for Watch/BLE)
        let sampled: [CLLocationCoordinate2D]
        if selected.count > maxPoints {
            let strideVal = Double(selected.count - 1) / Double(maxPoints - 1)
            sampled = (0..<maxPoints).map { idx in
                selected[min(selected.count - 1, Int((Double(idx) * strideVal).rounded()))]
            }
        } else {
            sampled = selected
        }

        return sampled.map { localMetersOffset(from: match.snappedCoordinate, to: $0) }
    }

    static func localMetersOffset(
        from origin: CLLocationCoordinate2D,
        to target: CLLocationCoordinate2D
    ) -> WatchMiniMapPoint {
        let cosLat = cos(origin.latitude * .pi / 180.0)
        let x = (target.longitude - origin.longitude) * metersPerDegreeLat * max(0.01, cosLat)
        let y = (target.latitude - origin.latitude) * metersPerDegreeLat
        return WatchMiniMapPoint(
            x: (x * 10).rounded() / 10,
            y: (y * 10).rounded() / 10
        )
    }

    static func bearingDegrees(from a: CLLocationCoordinate2D, to b: CLLocationCoordinate2D) -> Double {
        let lat1 = a.latitude * .pi / 180.0
        let lat2 = b.latitude * .pi / 180.0
        let dLon = (b.longitude - a.longitude) * .pi / 180.0
        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        var deg = atan2(y, x) * 180.0 / .pi
        if deg < 0 { deg += 360.0 }
        return deg
    }

    static func angularDifference(_ a: Double, _ b: Double) -> Double {
        let diff = abs(a - b).truncatingRemainder(dividingBy: 360.0)
        return diff > 180.0 ? 360.0 - diff : diff
    }
}
