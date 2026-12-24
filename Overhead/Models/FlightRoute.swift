import Foundation

struct FlightRoute: Equatable {
    struct Stop: Equatable {
        var code: String
        var city: String
        var coordinate: Coordinate
    }
    var origin: Stop
    var destination: Stop
    var airline: String?

    /// Routes are looked up by flight number, so an old one can turn up. Reject a route when the
    /// aircraft is nowhere near any sensible path between the two airports, or when it is landing or
    /// taking off somewhere the route doesn't mention.
    func isPlausible(for position: Coordinate, phase: FlightPhase = .unknown, track: Double? = nil) -> Bool {
        switch phase {
        case .approaching, .landing: if Geo.distanceKm(position, destination.coordinate) > 80 { return false }
        case .takeoff: if Geo.distanceKm(position, origin.coordinate) > 80 { return false }
        default: break
        }
        // High and well away from both ends, it should be pointing roughly at its destination.
        if let track, phase == .cruising, Geo.distanceKm(position, origin.coordinate) > 150, Geo.distanceKm(position, destination.coordinate) > 150 {
            let off = abs((Geo.bearing(from: position, to: destination.coordinate) - track + 540).truncatingRemainder(dividingBy: 360) - 180)
            if off > 100 { return false }
        }
        let direct = Geo.distanceKm(origin.coordinate, destination.coordinate)
        let viaAircraft = Geo.distanceKm(origin.coordinate, position) + Geo.distanceKm(position, destination.coordinate)
        return viaAircraft <= direct * 1.3 + 150
    }

    /// Kilometres added by going through this position, and by not pointing at the destination.
    private func misfit(_ position: Coordinate, track: Double?) -> Double {
        let detour = Geo.distanceKm(origin.coordinate, position) + Geo.distanceKm(position, destination.coordinate) - Geo.distanceKm(origin.coordinate, destination.coordinate)
        guard let track else { return detour }
        let off = abs((Geo.bearing(from: position, to: destination.coordinate) - track + 540).truncatingRemainder(dividingBy: 360) - 180)
        return detour + off
    }

    /// Each source lists one flight as one or more legs, best source first. Returns the leg being
    /// flown according to the first source that makes sense, or nil when none does.
    static func best(in sources: [[FlightRoute]], position: Coordinate, phase: FlightPhase, track: Double?) -> FlightRoute? {
        for legs in sources {
            let possible = legs.filter { $0.isPlausible(for: position, phase: phase, track: track) }
            if let leg = possible.min(by: { $0.misfit(position, track: track) < $1.misfit(position, track: track) }) { return leg }
        }
        return nil
    }

    /// YYZ, ATL, SJU becomes YYZ to ATL and ATL to SJU.
    static func legs(through stops: [Stop?], airline: String? = nil) -> [FlightRoute] {
        zip(stops, stops.dropFirst()).compactMap { from, to in
            guard let from, let to, from.code != to.code else { return nil }
            return FlightRoute(origin: from, destination: to, airline: airline)
        }
    }
}
