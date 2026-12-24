#if SIMULATION
import Foundation

/// Invented aircraft for checking the interface without using a live service.
/// Compiled only into simulation builds; a normal build does not contain this code.
struct SimulatedProvider: AircraftDataProvider {
    let name = "SIMULATED"
    let minimumInterval: TimeInterval = 1
    let started = Date()

    private struct Plane {
        var hex, callsign, registration, type, category: String
        var x, y, track, speed, altitude, rate: Double
    }

    private static let planes = [
        Plane(hex: "sim001", callsign: "ACA103", registration: "C-FVND", type: "B789", category: "A5", x: 4, y: -1, track: 292, speed: 240, altitude: 4250, rate: 1250),
        Plane(hex: "sim002", callsign: "BAW99", registration: "G-STBA", type: "B77W", category: "A5", x: -6, y: -5, track: 57, speed: 165, altitude: 2850, rate: -750),
        Plane(hex: "sim003", callsign: "CGABC", registration: "C-GABC", type: "C172", category: "A1", x: 1, y: -3, track: 118, speed: 104, altitude: 2400, rate: 0),
        Plane(hex: "sim004", callsign: "FDX901", registration: "N123AB", type: "B763", category: "A5", x: -17, y: -9, track: 62, speed: 180, altitude: 6000, rate: -900),
        Plane(hex: "sim005", callsign: "JZA8821", registration: "C-FXYZ", type: "E75L", category: "A3", x: 14, y: 11, track: 236, speed: 230, altitude: 8000, rate: -1200)
    ]

    static func route(for callsign: String) -> RouteLookupService.Answer {
        let yyz = FlightRoute.Stop(code: "YYZ", city: "TORONTO", coordinate: Coordinate(latitude: 43.6772, longitude: -79.6306))
        switch callsign {
        case "ACA103": return .found([[FlightRoute(origin: yyz, destination: .init(code: "YVR", city: "VANCOUVER", coordinate: Coordinate(latitude: 49.1939, longitude: -123.184)))]])
        case "BAW99": return .found([[FlightRoute(origin: .init(code: "LHR", city: "LONDON", coordinate: Coordinate(latitude: 51.4706, longitude: -0.4619)), destination: yyz)]])
        default: return .notListed
        }
    }

    func aircraft(near centre: Coordinate, radiusKm: Double) async throws -> [AircraftReport] {
        let now = Date(), elapsed = now.timeIntervalSince(started).truncatingRemainder(dividingBy: 180)
        return Self.planes.map { p in
            let start = Geo.destination(from: Geo.destination(from: centre, bearing: 90, distanceKm: p.x), bearing: 0, distanceKm: p.y)
            let here = Geo.destination(from: start, bearing: p.track, distanceKm: p.speed * Units.kmPerNauticalMile / 3600 * elapsed)
            return AircraftReport(hex: p.hex, callsign: p.callsign, registration: p.registration, typeCode: p.type, category: p.category, coordinate: here, altitudeFeet: p.altitude + p.rate * elapsed / 60, geometricAltitudeFeet: nil, isOnGround: false, groundSpeedKnots: p.speed, trackDegrees: p.track, verticalRateFpm: p.rate, positionDate: now)
        }
    }
}
#endif
