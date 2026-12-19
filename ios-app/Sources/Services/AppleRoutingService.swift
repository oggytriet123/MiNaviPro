import Foundation
import MapKit

final class AppleRoutingService {
    func fetchRoute(
        origin: CLLocationCoordinate2D,
        destination: CLLocationCoordinate2D,
        destinationName: String,
        mode: TravelMode,
        language: AppLanguage
    ) async throws -> NavRoute {
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: origin))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: destination))
        request.transportType = (mode == .walk) ? .walking : .automobile
        request.requestsAlternateRoutes = false

        let directions = MKDirections(request: request)
        let response = try await directions.calculate()
        guard let mkRoute = response.routes.first else {
            throw RoutingError.emptyRoute
        }

        let pointCount = mkRoute.polyline.pointCount
        guard pointCount >= 2 else {
            throw RoutingError.emptyRoute
        }

        var coords = Array(repeating: CLLocationCoordinate2D(), count: pointCount)
        mkRoute.polyline.getCoordinates(&coords, range: NSRange(location: 0, length: pointCount))
        let cumulative = NavRoute.buildCumulativeDistances(for: coords)

        var steps: [RouteStep] = []
        var searchStart = 0

        for (idx, mkStep) in mkRoute.steps.enumerated() {
            let stepCount = mkStep.polyline.pointCount
            var beginIdx = searchStart
            var endIdx = min(coords.count - 1, searchStart + max(1, stepCount - 1))

            if stepCount > 0 {
                var firstStepCoord = CLLocationCoordinate2D()
                mkStep.polyline.getCoordinates(&firstStepCoord, range: NSRange(location: 0, length: 1))
                beginIdx = closestIndex(to: firstStepCoord, in: coords, startingFrom: searchStart)

                var lastStepCoord = CLLocationCoordinate2D()
                mkStep.polyline.getCoordinates(&lastStepCoord, range: NSRange(location: stepCount - 1, length: 1))
                endIdx = closestIndex(to: lastStepCoord, in: coords, startingFrom: beginIdx)
                searchStart = endIdx
            }

            let rawInstruction = mkStep.instructions.trimmingCharacters(in: .whitespacesAndNewlines)
            let isFirst = (idx == 0)
            let instruction: String
            if rawInstruction.isEmpty {
                instruction = isFirst
                    ? L10n.text("Bắt đầu hành trình", "Start route", lang: language)
                    : L10n.text("Tiếp tục đi thẳng", "Continue straight", lang: language)
            } else {
                instruction = rawInstruction
            }

            let icon: ManeuverIcon = isFirst ? .depart : ManeuverIcon.fromInstructionText(instruction)
            let stepDuration = mkRoute.distance > 0
                ? mkRoute.expectedTravelTime * (mkStep.distance / mkRoute.distance)
                : 0

            steps.append(
                RouteStep(
                    id: idx,
                    instruction: instruction,
                    streetName: extractStreetName(from: instruction),
                    icon: icon,
                    distanceMeters: mkStep.distance,
                    durationSeconds: stepDuration,
                    beginShapeIndex: beginIdx,
                    endShapeIndex: endIdx
                )
            )
        }

        // Append an explicit arrival step at the final coordinate so upcoming-turn logic matches Valhalla
        let lastIndex = coords.count - 1
        if steps.last?.icon != .arrive {
            steps.append(
                RouteStep(
                    id: steps.count,
                    instruction: L10n.text("Bạn đã đến \(destinationName)", "Arrive at \(destinationName)", lang: language),
                    streetName: destinationName,
                    icon: .arrive,
                    distanceMeters: 0,
                    durationSeconds: 0,
                    beginShapeIndex: lastIndex,
                    endShapeIndex: lastIndex
                )
            )
        }

        return NavRoute(
            source: .appleMapKit,
            travelMode: mode,
            destinationName: destinationName,
            coordinates: coords,
            cumulativeDistances: cumulative,
            steps: steps,
            totalDistanceMeters: cumulative.last ?? mkRoute.distance,
            totalDurationSeconds: mkRoute.expectedTravelTime
        )
    }

    private func closestIndex(
        to target: CLLocationCoordinate2D,
        in coords: [CLLocationCoordinate2D],
        startingFrom startIndex: Int
    ) -> Int {
        guard !coords.isEmpty else { return 0 }
        let clampedStart = min(max(0, startIndex), coords.count - 1)
        var bestIdx = clampedStart
        var bestDist = Double.greatestFiniteMagnitude
        let targetLoc = CLLocation(latitude: target.latitude, longitude: target.longitude)

        for i in clampedStart..<coords.count {
            let d = targetLoc.distance(from: CLLocation(latitude: coords[i].latitude, longitude: coords[i].longitude))
            if d < bestDist {
                bestDist = d
                bestIdx = i
                if d < 3.0 { break }
            }
        }
        return bestIdx
    }

    private func extractStreetName(from instruction: String) -> String {
        let markers = [" vào ", " onto ", " on ", " theo ", " về hướng ", " toward "]
        for marker in markers {
            if let range = instruction.range(of: marker, options: .caseInsensitive) {
                let tail = String(instruction[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !tail.isEmpty { return tail }
            }
        }
        return instruction
    }
}
