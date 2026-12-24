import Foundation

struct Airport: Equatable {
    var iata: String
    var icao: String
    var name: String
    var city: String
    var coordinate: Coordinate
    var elevationFeet: Double?
    /// Small airfields are kept for route names but not drawn on the map.
    var isSmall = false

    /// IATA code where there is one.
    var code: String { iata.isEmpty ? icao : iata }
}

extension Airport: Decodable {
    /// Stored as a compact row: [iata, icao, name, city, latitude, longitude, elevation in feet],
    /// with an extra 1 at the end for a small airfield.
    init(from decoder: Decoder) throws {
        var row = try decoder.unkeyedContainer()
        iata = try row.decode(String.self)
        icao = try row.decode(String.self)
        name = try row.decode(String.self)
        city = try row.decode(String.self)
        coordinate = Coordinate(latitude: try row.decode(Double.self), longitude: try row.decode(Double.self))
        elevationFeet = try row.decodeIfPresent(Double.self)
        isSmall = !row.isAtEnd
    }
}
