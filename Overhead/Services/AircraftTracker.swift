import Foundation

/// Follows aircraft from one update to the next: trails, phases and expiry.
struct AircraftTracker {
    var trailDuration: TimeInterval
    var staleAfter: TimeInterval
    var removeAfter: TimeInterval
    private(set) var aircraft: [String: Aircraft] = [:]
    private var phases: [String: FlightPhaseService] = [:]
    static let maximumTrailPoints = 12

    init(trailDuration: TimeInterval, staleAfter: TimeInterval, removeAfter: TimeInterval) {
        self.trailDuration = trailDuration; self.staleAfter = staleAfter; self.removeAfter = removeAfter
    }

    mutating func update(with reports: [AircraftReport], nearestAirport: (Coordinate) -> Airport?) {
        for report in reports {
            let previous = aircraft[report.hex]
            // The same position reported twice is not a new observation.
            if let old = previous?.report, report.positionDate.timeIntervalSince(old.positionDate) < 1 { continue }
            var next = previous ?? Aircraft(report: report)
            var report = report
            if report.verticalRateFpm == nil, let old = previous?.report {
                report.verticalRateFpm = Self.derivedRate(from: old, to: report)
            }
            next.report = report
            next.trail.append(TrailPoint(coordinate: report.coordinate, date: report.positionDate))
            next.trail = Array(next.trail.suffix(Self.maximumTrailPoints))
            var service = phases[report.hex] ?? FlightPhaseService()
            next.phase = service.observe(report, airport: nearestAirport(report.coordinate))
            phases[report.hex] = service
            aircraft[report.hex] = next
        }
    }

    mutating func expire(at now: Date) {
        for (hex, plane) in aircraft {
            if plane.age(at: now) > removeAfter { aircraft[hex] = nil; phases[hex] = nil; continue }
            let keep = isStale(plane, at: now) ? [] : plane.trail.filter { now.timeIntervalSince($0.date) <= trailDuration }
            if keep.count != plane.trail.count { aircraft[hex]?.trail = keep }
        }
    }

    func isStale(_ plane: Aircraft, at now: Date) -> Bool { plane.age(at: now) > staleAfter }

    private static func derivedRate(from old: AircraftReport, to new: AircraftReport) -> Double? {
        let seconds = new.positionDate.timeIntervalSince(old.positionDate)
        guard (5...90).contains(seconds), let a = old.altitudeFeet, let b = new.altitudeFeet else { return nil }
        return (b - a) / seconds * 60
    }
}
