import Foundation

struct Coordinate: Equatable {
    var latitude: Double
    var longitude: Double
}

enum AircraftShape: String {
    case airliner, regional, light, helicopter, cargo, generic
}

/// One observation of one aircraft, exactly as reported. Missing values stay nil.
struct AircraftReport: Equatable {
    var hex: String
    var callsign: String?
    var registration: String?
    var typeCode: String?
    var typeDescription: String?
    var category: String?
    var isMilitary = false
    var coordinate: Coordinate
    /// Barometric altitude above sea level, or the GPS altitude when that is all there is.
    var altitudeFeet: Double?
    /// GPS altitude, better for judging how high something is above the observer.
    var geometricAltitudeFeet: Double?
    var isOnGround: Bool
    var groundSpeedKnots: Double?
    var trackDegrees: Double?
    var verticalRateFpm: Double?
    var positionDate: Date
}

struct TrailPoint: Equatable {
    var coordinate: Coordinate
    var date: Date
}

/// An aircraft being followed: its latest report plus what we worked out from earlier ones.
struct Aircraft: Equatable, Identifiable {
    var report: AircraftReport
    var trail: [TrailPoint] = []
    var phase: FlightPhase = .unknown

    var id: String { report.hex }

    /// Callsign, or registration, or ICAO address: always something real.
    var displayName: String {
        report.callsign ?? report.registration?.replacingOccurrences(of: "-", with: "") ?? report.hex.uppercased()
    }

    func age(at now: Date) -> TimeInterval { now.timeIntervalSince(report.positionDate) }
}
