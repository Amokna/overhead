import Foundation

/// The JSON shared by adsb.fi and adsb.lol (both use the readsb format).
struct AircraftResponse: Decodable {
    var aircraft: [RawAircraft]

    private enum Keys: String, CodingKey { case ac, aircraft }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Keys.self)
        let key: Keys = box.contains(.ac) ? .ac : .aircraft
        // One malformed aircraft must not lose the rest of the sky.
        aircraft = try box.decode([Lossy<RawAircraft>].self, forKey: key).compactMap(\.value)
    }

    static func reports(from data: Data, receivedAt now: Date) throws -> [AircraftReport] {
        try JSONDecoder().decode(AircraftResponse.self, from: data).aircraft.compactMap { $0.report(receivedAt: now) }
    }
}

private struct Lossy<Value: Decodable>: Decodable {
    let value: Value?
    init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
}

struct RawAircraft: Decodable {
    /// Barometric altitude arrives as a number, or as the word "ground".
    enum Altitude: Decodable, Equatable {
        case feet(Double), ground
        init(from decoder: Decoder) throws {
            let box = try decoder.singleValueContainer()
            if let feet = try? box.decode(Double.self) { self = .feet(feet); return }
            guard try box.decode(String.self) == "ground" else {
                throw DecodingError.dataCorruptedError(in: box, debugDescription: "Unknown altitude")
            }
            self = .ground
        }
    }

    var hex: String
    var flight: String?
    var r: String?
    var t: String?
    var desc: String?
    var category: String?
    var dbFlags: Int?
    var lat: Double?
    var lon: Double?
    var altBaro: Altitude?
    var altGeom: Double?
    var gs: Double?
    var track: Double?
    var trueHeading: Double?
    var baroRate: Double?
    var geomRate: Double?
    var seenPos: Double?

    private enum CodingKeys: String, CodingKey {
        case hex, flight, r, t, desc, category, dbFlags, lat, lon, gs, track
        case altBaro = "alt_baro", altGeom = "alt_geom", trueHeading = "true_heading"
        case baroRate = "baro_rate", geomRate = "geom_rate", seenPos = "seen_pos"
    }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        hex = try box.decode(String.self, forKey: .hex)
        // Any other field may be missing or malformed; treat both as "not known".
        func read<T: Decodable>(_ key: CodingKeys) -> T? { try? box.decodeIfPresent(T.self, forKey: key) }
        flight = read(.flight); r = read(.r); t = read(.t); desc = read(.desc)
        category = read(.category); dbFlags = read(.dbFlags)
        lat = read(.lat); lon = read(.lon)
        altBaro = read(.altBaro); altGeom = read(.altGeom)
        gs = read(.gs); track = read(.track); trueHeading = read(.trueHeading)
        baroRate = read(.baroRate); geomRate = read(.geomRate); seenPos = read(.seenPos)
    }

    func report(receivedAt now: Date) -> AircraftReport? {
        guard let lat, let lon, abs(lat) <= 90, abs(lon) <= 180, !(lat == 0 && lon == 0), !hex.isEmpty else { return nil }
        // Category C is airport vehicles and fixed obstacles.
        if let category, category.hasPrefix("C") { return nil }
        if let t, ["GND", "SERV", "TWR", "GRND"].contains(t) { return nil }
        var barometric: Double?
        if case .feet(let feet)? = altBaro { barometric = feet }
        return AircraftReport(
            hex: hex.lowercased(), callsign: flight.cleaned, registration: r.cleaned,
            typeCode: t.cleaned, typeDescription: desc.cleaned, category: category.cleaned,
            isMilitary: ((dbFlags ?? 0) & 1) == 1,
            coordinate: Coordinate(latitude: lat, longitude: lon),
            altitudeFeet: barometric ?? altGeom, geometricAltitudeFeet: altGeom,
            isOnGround: altBaro == .ground, groundSpeedKnots: gs, trackDegrees: track ?? trueHeading,
            verticalRateFpm: baroRate ?? geomRate,
            positionDate: now.addingTimeInterval(-max(0, seenPos ?? 0)))
    }
}

private extension Optional where Wrapped == String {
    var cleaned: String? {
        guard let text = self?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty, !text.hasPrefix("@@") else { return nil }
        return text.uppercased()
    }
}
