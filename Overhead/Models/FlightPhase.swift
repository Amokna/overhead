import Foundation

enum FlightPhase: String, CaseIterable {
    case onGround = "ON GROUND"
    case taxiing = "TAXIING"
    case takeoff = "TAKEOFF"
    case climbing = "CLIMBING"
    case cruising = "CRUISING"
    case descending = "DESCENDING"
    case approaching = "APPROACHING"
    case landing = "LANDING"
    case unknown = "UNKNOWN"

    func colour(in palette: Palette) -> UInt32 {
        switch self {
        case .onGround, .taxiing, .unknown: return palette.grey
        case .takeoff, .climbing: return palette.green
        case .cruising: return palette.aircraftType
        case .descending, .approaching: return palette.amber
        case .landing: return palette.orange
        }
    }
}
