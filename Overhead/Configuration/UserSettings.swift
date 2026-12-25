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
    var headerSize = HeaderSize.full
    var theme = ColourTheme.classic
    /// Falling snow and lights with the Christmas look.
    var showsSnow = true
    /// Bells in the background, only with the Christmas look.
    var playsMusic = true
    var wantsMusic: Bool { theme == .christmas && playsMusic }
    /// Colours picked one by one on top of the theme, by element name.
    var colours: [String: UInt32] = [:]

    static let selectionChoices: [Double] = [10, 15, 25, 45, 60, 120]
    static let refreshChoices: [Double] = [10, 15, 30, 60]
    static let overheadChoices: [Double] = [3, 5, 10, 15, 25]
    static let radarChoices: [Double] = [5, 10, 25, 50, 100]

    /// The next distance the map can show, or nil at either end.
    func zoomed(in closer: Bool) -> Double? {
        closer ? Self.radarChoices.last { $0 < radarRadiusKm } : Self.radarChoices.first { $0 > radarRadiusKm }
    }

    init(_ c: AppConfiguration = .current) {
        selectionDuration = c.selectionDuration; cycles = c.cyclesAutomatically; refreshInterval = c.refreshInterval
        overheadRadiusKm = c.overheadRadiusKm; radarRadiusKm = c.radarRadiusKm
        showsRings = c.showsRadarRings; showsTrail = c.showsTrails; showsGrounded = c.showsGroundedAircraft; isMetric = c.isMetric; headerSize = c.headerSize
    }

    /// The colours in use before anything is adjusted for readability.
    func chosenPalette(_ classic: Palette = AppConfiguration.current.palette) -> Palette {
        var p = theme.palette(classic: classic)
        for element in ColourElement.allCases { if let own = colours[element.rawValue] { p[keyPath: element.path] = own & 0xFFFFFF } }
        return p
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
        read(.headerSize, &headerSize); read(.theme, &theme); read(.showsSnow, &showsSnow); read(.playsMusic, &playsMusic); read(.colours, &colours)
    }

    /// The configuration the app runs on, with impossible combinations put right.
    func applied(to base: AppConfiguration = .current) -> AppConfiguration {
        var c = base
        c.selectionDuration = min(max(selectionDuration, 5), 600)
        c.cyclesAutomatically = cycles
        c.refreshInterval = min(max(refreshInterval, 10), 600)
        c.overheadRadiusKm = min(max(overheadRadiusKm, 1), 100)
        c.radarRadiusKm = min(max(radarRadiusKm, 5), 200)
        // Zoomed in close, the overhead area can be larger than the map. Its aircraft are still needed.
        c.retrievalRadiusKm = max(c.radarRadiusKm, c.overheadRadiusKm) * 1.2
        c.ringDistancesKm = (1...5).map { c.radarRadiusKm / 5 * Double($0) }
        c.showsRadarRings = showsRings; c.showsTrails = showsTrail; c.showsGroundedAircraft = showsGrounded; c.isMetric = isMetric
        c.headerSize = headerSize
        c.palette = chosenPalette(base.palette).madeReadable()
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
