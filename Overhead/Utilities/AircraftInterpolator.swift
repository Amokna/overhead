import Foundation

/// Moves an aircraft along its reported track between real observations, for a short time only.
enum AircraftInterpolator {
    static func position(of report: AircraftReport, at now: Date, limit: TimeInterval) -> Coordinate {
        guard !report.isOnGround, let speed = report.groundSpeedKnots, speed > 20, let track = report.trackDegrees else { return report.coordinate }
        let seconds = min(max(0, now.timeIntervalSince(report.positionDate)), limit)
        return Geo.destination(from: report.coordinate, bearing: track, distanceKm: speed * Units.kmPerNauticalMile / 3600 * seconds)
    }
}
