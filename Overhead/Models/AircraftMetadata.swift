import Foundation

struct AircraftMetadata: Equatable {
    /// Readable model such as "BOEING 787-9".
    var model: String?
    var airline: String?
    var shape: AircraftShape = .generic
}
