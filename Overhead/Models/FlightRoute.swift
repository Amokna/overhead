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
    func isPlausible(for position: Coordinate, phase: FlightPhase = .unknown) -> Bool {
        switch phase {
        case .approaching, .landing: if Geo.distanceKm(position, destination.coordinate) > 80 { return false }
        case .takeoff: if Geo.distanceKm(position, origin.coordinate) > 80 { return false }
        default: break
        }
        let direct = Geo.distanceKm(origin.coordinate, destination.coordinate)
        let viaAircraft = Geo.distanceKm(origin.coordinate, position) + Geo.distanceKm(position, destination.coordinate)
        return viaAircraft <= direct * 1.3 + 150
    }
}
