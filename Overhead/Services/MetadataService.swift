import Foundation

/// Names for aircraft types, airlines and airports, from the files bundled with the app.
struct MetadataService {
    let types: [String: AircraftTypeInfo]
    private let routes: BundledRoutes?
    private let airportsByCode: [String: Airport]
    private let airlines: [String: String]
    /// Airports within reach of the radar; the rest of the world is dropped to save memory.
    let nearbyAirports: [Airport]
    var hasRoutes: Bool { routes != nil }

    static let cargoAirlines: Set<String> = ["FDX", "UPS", "CJT", "GTI", "CLX", "BOX", "GEC", "CKS", "ABX", "ATN", "MPH", "PAC", "DHK", "BCS", "MAL", "TAY", "NCB", "SOO"]

    init(types: Data?, airlines: Data?, airports: Data?, routes: BundledRoutes? = nil, around centre: Coordinate, reachKm: Double = 90) {
        let decoder = JSONDecoder()
        self.types = types.flatMap { try? decoder.decode([String: AircraftTypeInfo].self, from: $0) } ?? [:]
        self.airlines = airlines.flatMap { try? decoder.decode([String: String].self, from: $0) } ?? [:]
        let all = airports.flatMap { try? decoder.decode([Airport].self, from: $0) } ?? []
        self.routes = routes
        airportsByCode = Dictionary(all.map { ($0.icao, $0) }, uniquingKeysWith: { first, _ in first })
        nearbyAirports = all.filter { !$0.isSmall && Geo.distanceKm($0.coordinate, centre) <= reachKm }
    }

    init(bundle: Bundle, around centre: Coordinate) {
        func file(_ name: String) -> Data? { bundle.url(forResource: name, withExtension: "json").flatMap { try? Data(contentsOf: $0) } }
        self.init(types: file("AircraftTypes"), airlines: file("Airlines"), airports: file("Airports"), routes: BundledRoutes(bundle: bundle), around: centre)
    }

    /// The same data seen from another place, without reading the files again.
    func moved(to centre: Coordinate, reachKm: Double = 90) -> MetadataService { MetadataService(copying: self, centre: centre, reachKm: reachKm) }

    private init(copying other: MetadataService, centre: Coordinate, reachKm: Double) {
        types = other.types; airlines = other.airlines; routes = other.routes; airportsByCode = other.airportsByCode
        nearbyAirports = other.airportsByCode.values.filter { !$0.isSmall && Geo.distanceKm($0.coordinate, centre) <= reachKm }
    }

    /// The route from the built-in list, as legs. Nil when the flight isn't in it.
    func builtInRoute(for callsign: String) -> [FlightRoute]? {
        guard let codes = routes?.airports(for: callsign) else { return nil }
        let legs = FlightRoute.legs(through: codes.map { code in
            airportsByCode[code].map { .init(code: $0.code, city: ($0.city.isEmpty ? $0.name : $0.city).uppercased(), coordinate: $0.coordinate) }
        })
        return legs.isEmpty ? nil : legs
    }

    func nearestAirport(to position: Coordinate) -> Airport? {
        nearbyAirports.min { Geo.distanceKm($0.coordinate, position) < Geo.distanceKm($1.coordinate, position) }
    }

    func metadata(for report: AircraftReport) -> AircraftMetadata {
        let entry = report.typeCode.flatMap { types[$0] }
        var result = AircraftMetadata(model: entry?.name ?? report.typeDescription, page: entry?.page)
        let prefix = report.callsign.flatMap { RouteLookupService.hasPublishedRoute($0) ? String($0.prefix(3)) : nil }
        result.airline = prefix.flatMap { airlines[$0] }
        if let prefix, Self.cargoAirlines.contains(prefix), report.category != "A1" { result.shape = .cargo }
        else if let known = entry.flatMap({ AircraftShape(rawValue: $0.shape) }) { result.shape = known }
        else {
            switch report.category {
            case "A7": result.shape = .helicopter
            case "A1", "B1", "B4": result.shape = .light
            case "A2": result.shape = .regional
            case "A3", "A4", "A5": result.shape = .airliner
            default: result.shape = .generic
            }
        }
        return result
    }
}
