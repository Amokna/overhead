import Foundation

/// The choices made in the app's own settings screen, kept on the phone.
/// Anything not chosen there still comes from AppConfiguration.swift.
struct UserSettings: Codable, Equatable {
    var selectionDuration: Double
    var cycles: Bool
    var refreshInterval: Double
    var overheadRadiusKm: Double
    var radarRadiusKm: Double
    var showsPhoto = true
    var showsRoute = true
    var showsPhase = true
    var showsRings: Bool
    var showsTrail: Bool
    var showsGrounded: Bool
    var isMetric: Bool

    static let selectionChoices: [Double] = [10, 15, 25, 45, 60, 120]
    static let refreshChoices: [Double] = [10, 15, 30, 60]
    static let overheadChoices: [Double] = [3, 5, 10, 15, 25]
    static let radarChoices: [Double] = [10, 25, 50, 100]

    init(_ c: AppConfiguration = .current) {
        selectionDuration = c.selectionDuration; cycles = c.cyclesAutomatically; refreshInterval = c.refreshInterval
        overheadRadiusKm = c.overheadRadiusKm; radarRadiusKm = c.radarRadiusKm
        showsRings = c.showsRadarRings; showsTrail = c.showsTrails; showsGrounded = c.showsGroundedAircraft; isMetric = c.isMetric
    }

    /// Settings saved by an older version may lack newer choices; those keep their defaults.
    init(from decoder: Decoder) throws {
        self.init()
        let box = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ value: inout T) { if let saved = try? box.decodeIfPresent(T.self, forKey: key) { value = saved } }
        read(.selectionDuration, &selectionDuration); read(.cycles, &cycles); read(.refreshInterval, &refreshInterval)
        read(.overheadRadiusKm, &overheadRadiusKm); read(.radarRadiusKm, &radarRadiusKm)
        read(.showsPhoto, &showsPhoto); read(.showsRoute, &showsRoute); read(.showsPhase, &showsPhase)
        read(.showsRings, &showsRings); read(.showsTrail, &showsTrail); read(.showsGrounded, &showsGrounded); read(.isMetric, &isMetric)
    }

    /// The configuration the app runs on, with impossible combinations put right.
    func applied(to base: AppConfiguration = .current) -> AppConfiguration {
        var c = base
        c.selectionDuration = min(max(selectionDuration, 5), 600)
        c.cyclesAutomatically = cycles
        c.refreshInterval = min(max(refreshInterval, 10), 600)
        c.overheadRadiusKm = min(max(overheadRadiusKm, 1), 100)
        c.radarRadiusKm = min(max(radarRadiusKm, c.overheadRadiusKm, 5), 200)
        c.retrievalRadiusKm = c.radarRadiusKm * 1.2
        c.ringDistancesKm = (1...5).map { c.radarRadiusKm / 5 * Double($0) }
        c.showsRadarRings = showsRings; c.showsTrails = showsTrail; c.showsGroundedAircraft = showsGrounded; c.isMetric = isMetric
        return c
    }

    private static let key = "userSettings"
    static func load(from defaults: UserDefaults = .standard) -> UserSettings {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(UserSettings.self, from: $0) } ?? UserSettings()
    }
    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}
