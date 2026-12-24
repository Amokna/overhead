import Foundation

/// Finished text for the information panel. Built here so it can be tested without a screen.
struct AircraftPanel: Equatable {
    var callsign: String
    var airline: String
    var typeCode: String
    var model: String
    var registration: String
    /// "YYZ → YVR", or nil for ROUTE UNKNOWN.
    var route: String?
    var cities: String
    var isRoutePending: Bool
    var phase: FlightPhase
    var altitude: String
    var altitudeUnit: String
    var verticalRate: String
    var speed: String
    var speedUnit: String
    var distance: String
}

struct IdlePanel: Equatable {
    var aircraftInRange: Int
    var closest: String?
}

enum PanelContent: Equatable {
    case connecting
    case noData
    case idle(IdlePanel)
    case aircraft(AircraftPanel)
}

enum PanelFormatter {
    static func panel(for plane: Aircraft, metadata: AircraftMetadata, route: RouteLookupService.Answer?, isRoutePending: Bool = false, position: Coordinate, observer: Coordinate, speedInKmh: Bool) -> AircraftPanel {
        let r = plane.report
        var found: FlightRoute?
        if case .found(let candidate)? = route, candidate.isPlausible(for: r.coordinate, phase: plane.phase) { found = candidate }
        let airlineFlight = r.callsign.map(RouteLookupService.hasPublishedRoute) ?? false
        let listed: FlightRoute? = { if case .found(let any)? = route { return any }; return nil }()
        let airline = metadata.airline ?? listed?.airline ?? (r.isMilitary ? "MILITARY" : airlineFlight ? "AIRLINE UNKNOWN" : "PRIVATE / OTHER")
        let distance = Geo.distanceKm(observer, position)
        return AircraftPanel(
            callsign: plane.displayName, airline: airline,
            typeCode: r.typeCode ?? "UNKNOWN", model: metadata.model ?? "MODEL UNKNOWN",
            registration: r.registration ?? "UNKNOWN",
            route: found.map { "\($0.origin.code) → \($0.destination.code)" },
            cities: found.map { "\($0.origin.city) → \($0.destination.city)" } ?? "",
            isRoutePending: isRoutePending,
            phase: plane.phase,
            altitude: r.isOnGround ? "GROUND" : r.altitudeFeet.map(Units.grouped) ?? "---",
            altitudeUnit: r.isOnGround || r.altitudeFeet == nil ? "" : "FT",
            verticalRate: verticalRate(r),
            speed: r.groundSpeedKnots.map { Units.grouped(speedInKmh ? Units.kilometresPerHour(knots: $0) : $0) } ?? "---",
            speedUnit: r.groundSpeedKnots == nil ? "" : speedInKmh ? "KM/H" : "KT",
            distance: kilometres(distance) + " " + Geo.compassPoint(Geo.bearing(from: observer, to: position)))
    }

    static func verticalRate(_ r: AircraftReport) -> String {
        guard !r.isOnGround else { return "" }
        guard let rate = r.verticalRateFpm else { return "RATE UNKNOWN" }
        if abs(rate) < 100 { return "→ LEVEL" }
        return (rate > 0 ? "↑ +" : "↓ -") + Units.grouped(abs(rate)) + " FPM"
    }

    static func kilometres(_ km: Double) -> String {
        let tenths = Int((km * 10).rounded())
        return "\(tenths / 10).\(tenths % 10) KM"
    }

    static func age(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        return s < 3600 ? String(format: "%02d:%02d", s / 60, s % 60) : "\(s / 3600)H \(s % 3600 / 60)M"
    }
}
