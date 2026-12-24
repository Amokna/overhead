import Foundation

enum Geo {
    static let earthRadiusKm = 6371.0

    static func distanceKm(_ a: Coordinate, _ b: Coordinate) -> Double {
        let p = a.latitude.radians, q = b.latitude.radians
        let x = sin((q - p) / 2), y = sin((b.longitude - a.longitude).radians / 2)
        return 2 * earthRadiusKm * asin(min(1, (x * x + cos(p) * cos(q) * y * y).squareRoot()))
    }

    /// Degrees clockwise from north, 0 to 360.
    static func bearing(from a: Coordinate, to b: Coordinate) -> Double {
        let p = a.latitude.radians, q = b.latitude.radians, l = (b.longitude - a.longitude).radians
        let degrees = atan2(sin(l) * cos(q), cos(p) * sin(q) - sin(p) * cos(q) * cos(l)) * 180 / .pi
        return (degrees + 360).truncatingRemainder(dividingBy: 360)
    }

    static func destination(from a: Coordinate, bearing: Double, distanceKm: Double) -> Coordinate {
        let d = distanceKm / earthRadiusKm, t = bearing.radians, p = a.latitude.radians
        let q = asin(sin(p) * cos(d) + cos(p) * sin(d) * cos(t))
        let l = a.longitude.radians + atan2(sin(t) * sin(d) * cos(p), cos(d) - sin(p) * sin(q))
        let longitude = (l * 180 / .pi + 540).truncatingRemainder(dividingBy: 360) - 180
        return Coordinate(latitude: q * 180 / .pi, longitude: longitude)
    }

    /// Angle above the horizon, 90 being straight up.
    static func elevationAngle(distanceKm: Double, heightKm: Double) -> Double {
        atan2(heightKm, max(distanceKm, 0.001)) * 180 / .pi
    }

    static func compassPoint(_ bearing: Double) -> String {
        ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][Int((bearing / 45).rounded()) % 8]
    }
}

extension Double {
    var radians: Double { self * .pi / 180 }
}
