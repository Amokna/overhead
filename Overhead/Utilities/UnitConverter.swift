import Foundation

enum Units {
    static let kmPerNauticalMile = 1.852
    static let metresPerFoot = 0.3048
    static func kilometresPerHour(knots: Double) -> Double { knots * kmPerNauticalMile }
    static func nauticalMiles(km: Double) -> Double { km / kmPerNauticalMile }

    /// 12500 becomes "12,500", the same on every phone language.
    static func grouped(_ value: Double) -> String {
        let number = Int(value.rounded())
        var digits = String(abs(number)), out = ""
        while digits.count > 3 { out = "," + digits.suffix(3) + out; digits.removeLast(3) }
        return (number < 0 ? "-" : "") + digits + out
    }
}
