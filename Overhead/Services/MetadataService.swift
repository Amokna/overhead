import Foundation

/// Names for aircraft types, airlines and airports, from the files bundled with the app.
struct MetadataService {
    private struct TypeEntry: Decodable { var name: String; var shape: String }
    private let types: [String: TypeEntry]
    private let airlines: [String: String]
    /// Airports within reach of the radar; the rest of the world is dropped to save memory.
    let nearbyAirports: [Airport]

    static let cargoAirlines: Set<String> = ["FDX", "UPS", "CJT", "GTI", "CLX", "BOX", "GEC", "CKS", "ABX", "ATN", "MPH", "PAC", "DHK", "BCS", "MAL", "TAY", "NCB", "SOO"]

    init(types: Data?, airlines: Data?, airports: Data?, around centre: Coordinate, reachKm: Double = 90) {
        let decoder = JSONDecoder()
        self.types = types.flatMap { try? decoder.decode([String: TypeEntry].self, from: $0) } ?? [:]
        self.airlines = airlines.flatMap { try? decoder.decode([String: String].self, from: $0) } ?? [:]
        let all = airports.flatMap { try? decoder.decode([Airport].self, from: $0) } ?? []
        nearbyAirports = all.filter { Geo.distanceKm($0.coordinate, centre) <= reachKm }
    }

    init(bundle: Bundle, around centre: Coordinate) {
        func file(_ name: String) -> Data? { bundle.url(forResource: name, withExtension: "json").flatMap { try? Data(contentsOf: $0) } }
        self.init(types: file("AircraftTypes"), airlines: file("Airlines"), airports: file("Airports"), around: centre)
    }

    func nearestAirport(to position: Coordinate) -> Airport? {
        nearbyAirports.min { Geo.distanceKm($0.coordinate, position) < Geo.distanceKm($1.coordinate, position) }
    }

    func metadata(for report: AircraftReport) -> AircraftMetadata {
        let entry = report.typeCode.flatMap { types[$0] }
        var result = AircraftMetadata(model: entry?.name ?? report.typeDescription)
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
