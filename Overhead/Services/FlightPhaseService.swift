import Foundation

/// Estimates one aircraft's phase. A change needs two matching observations in a row.
struct FlightPhaseService {
    static let observationsNeeded = 2
    private(set) var phase: FlightPhase = .unknown
    private var candidate: FlightPhase = .unknown
    private var count = 0
    private var wasOnGround: Bool?

    mutating func observe(_ report: AircraftReport, airport: Airport?) -> FlightPhase {
        let estimate = Self.estimate(report, airport: airport, previous: phase)
        // Leaving or touching the ground is reported directly, so there is nothing to wait for.
        let crossed = wasOnGround.map { $0 != report.isOnGround } ?? false
        wasOnGround = report.isOnGround
        if estimate == phase { count = 0; candidate = phase; return phase }
        if estimate == candidate { count += 1 } else { candidate = estimate; count = 1 }
        // The first real answer replaces "unknown" at once; after that, be sure before switching.
        if crossed || phase == .unknown || count >= Self.observationsNeeded { phase = estimate; count = 0 }
        return phase
    }

    static func estimate(_ r: AircraftReport, airport: Airport?, previous: FlightPhase) -> FlightPhase {
        let speed = r.groundSpeedKnots
        if r.isOnGround {
            guard let speed else { return .onGround }
            if speed <= 3 { return .onGround }
            if speed <= 45 { return .taxiing }
            switch previous { // Fast on the ground: which way was it going?
            case .onGround, .taxiing, .takeoff: return .takeoff
            case .approaching, .landing, .descending: return .landing
            default: return .unknown
            }
        }
        guard let altitude = r.altitudeFeet else { return .unknown }
        let distance = airport.map { Geo.distanceKm(r.coordinate, $0.coordinate) } ?? .infinity
        let height = airport?.elevationFeet.map { altitude - $0 }
        func isNear(_ km: Double, below feet: Double) -> Bool { distance <= km && (height ?? .infinity) < feet }

        guard let rate = r.verticalRateFpm else { return altitude >= 28_000 ? .cruising : .unknown }
        if rate > 300 { return isNear(8, below: 1_500) ? .takeoff : .climbing }
        if rate < -300 {
            if isNear(8, below: 1_000) { return .landing }
            return isNear(40, below: 6_000) ? .approaching : .descending
        }
        if altitude >= 15_000 { return .cruising }
        // Just airborne: the reported rate often lags behind the climb.
        if isNear(8, below: 1_500), [.onGround, .taxiing, .takeoff].contains(previous) { return .takeoff }
        // Level and low. Airliners pause like this while climbing and descending.
        if isNear(8, below: 1_000), previous == .approaching || previous == .landing { return .landing }
        if isNear(25, below: 4_000), previous == .descending || previous == .approaching || previous == .landing { return .approaching }
        if previous == .climbing || previous == .descending || previous == .approaching { return previous }
        let staysLow = r.category == "A1" || r.category == "A7" || r.category?.hasPrefix("B") == true
        return staysLow && (speed ?? 0) > 40 ? .cruising : .unknown
    }
}
