import Foundation

/// A fixed observer position. Kept on the phone only, never in the source code or the build.
struct ObserverLocation: Codable, Equatable {
    var latitude: Double
    var longitude: Double
    var elevationMetres: Double

    static var defaultLocation: ObserverLocation {
        let c = AppConfiguration.current
        return ObserverLocation(latitude: c.observerLatitude, longitude: c.observerLongitude, elevationMetres: c.observerElevationMetres)
    }

    private static let key = "observerLocation"

    static func load(from defaults: UserDefaults = .standard) -> ObserverLocation {
        guard let data = defaults.data(forKey: key),
              let saved = try? JSONDecoder().decode(ObserverLocation.self, from: data) else { return defaultLocation }
        return saved
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }

    /// Reads `overhead://location?lat=43.65&lon=-79.38&elev=100`. Returns nil for anything else.
    static func parse(_ url: URL) -> ObserverLocation? {
        guard url.scheme?.lowercased() == "overhead", url.host?.lowercased() == "location",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
        func number(_ name: String) -> Double? {
            items.first { $0.name == name }?.value.flatMap(Double.init).flatMap { $0.isFinite ? $0 : nil }
        }
        guard let lat = number("lat"), let lon = number("lon"), abs(lat) <= 85, abs(lon) <= 180 else { return nil }
        let elevation = number("elev") ?? defaultLocation.elevationMetres
        guard (-500...9000).contains(elevation) else { return nil }
        return ObserverLocation(latitude: lat, longitude: lon, elevationMetres: elevation)
    }
}
