import Foundation

struct AircraftMetadata: Equatable {
    /// Readable model such as "BOEING 787-9".
    var model: String?
    var airline: String?
    var shape: AircraftShape = .generic
    /// Title of the Wikipedia article about this kind of aircraft, used to find a photo.
    var page: String?
}

/// What is known about a kind of aircraft. Sizes are in feet and pounds, as the FAA lists them.
struct AircraftTypeInfo: Decodable, Equatable {
    var name: String
    var shape: String
    var page: String?
    var span: Double?
    var rotor: Double?
    var length: Double?
    var height: Double?
    var mtow: Double?
    var engines: Int?
    var engine: String?
    var wake: String?

    /// Label and value pairs, leaving out anything unknown.
    var facts: [[String]] {
        func size(_ feet: Double?) -> String? { feet.map { "\(Self.tenths($0 * Units.metresPerFoot)) M / \(Units.grouped($0)) FT" } }
        let power: String? = engine.map { kind in engines.map { "\($0) × \(kind)" } ?? kind }
        let weight = mtow.map { "\(Units.grouped($0 * 0.45359237)) KG" }
        return [("WINGSPAN", size(span)), ("ROTOR", size(rotor)), ("LENGTH", size(length)), ("HEIGHT", size(height)),
                ("MAX TAKEOFF WEIGHT", weight), ("ENGINES", power), ("WAKE CATEGORY", wake)].compactMap { label, value in value.map { [label, $0] } }
    }

    private static func tenths(_ value: Double) -> String {
        let t = Int((value * 10).rounded())
        return "\(t / 10).\(t % 10)"
    }

    var kind: String {
        switch AircraftShape(rawValue: shape) {
        case .airliner: return "LARGE AIRCRAFT"
        case .regional: return "REGIONAL / BUSINESS"
        case .light: return "SMALL AIRCRAFT"
        case .helicopter: return "HELICOPTER"
        default: return "AIRCRAFT"
        }
    }
}
