import Foundation

/// Every adjustable setting lives here. Change a value, push to GitHub, install the new build.
///
/// These are the starting values. The location and the most useful choices can also be changed in
/// the app itself, and are then kept on the phone, so your home never has to enter the repository.
struct AppConfiguration {
    static let current = AppConfiguration()

    // MARK: Observer (Toronto Pearson, the development location)
    var observerLatitude = 43.6777
    var observerLongitude = -79.6248
    var observerElevationMetres = 173.0

    // MARK: Ranges
    var radarRadiusKm = 25.0
    var overheadRadiusKm = 5.0
    var retrievalRadiusKm = 30.0
    var ringDistancesKm: [Double] = [5, 10, 15, 20, 25]

    // MARK: Timing (seconds)
    var refreshInterval: TimeInterval = 15
    var selectionDuration: TimeInterval = 25
    var trailDuration: TimeInterval = 90
    var staleAfter: TimeInterval = 45
    var removeAfter: TimeInterval = 90
    /// Aircraft stop being moved forward this long after their last real position.
    var extrapolationLimit: TimeInterval = 30
    var requestTimeout: TimeInterval = 10
    var maximumBackoff: TimeInterval = 300

    // MARK: Behaviour
    var maximumAircraftDisplayed = 40
    var showsTrails = true
    var showsRadarRings = true
    var showsGroundedAircraft = false
    var cyclesAutomatically = true
    var dataProvider: ProviderKind = .adsbFi

    // MARK: Units
    /// False: feet and knots. True: metres and km/h.
    var isMetric = false

    // MARK: Day and night (local time, 24 hour clock; brightness 0 to 1)
    /// When false, the app never touches the screen brightness, day or night.
    var dimsAtNight = false
    var dayStartsAt = DayTime(hour: 7, minute: 0)
    var nightStartsAt = DayTime(hour: 22, minute: 0)
    var dayBrightness = 0.6
    var nightBrightness = 0.1
    /// Extra darkening drawn over the interface at night, 0 (none) to 1 (black).
    var nightDimming = 0.35

    // MARK: Look
    var palette = Palette()
    var headerSize = HeaderSize.full
    var fontSizes = FontSizes()
    /// Tints Apple's dark map toward the palette. 0 leaves the map as Apple draws it.
    var mapTintStrength = 0.45
}

struct DayTime: Equatable {
    var hour: Int
    var minute: Int
    var minutes: Int { hour * 60 + minute }
}

/// The yellow strip at the top.
enum HeaderSize: String, Codable, CaseIterable { case full, small, off }

/// Colours as 0xRRGGBB.
struct Palette: Equatable {
    var background: UInt32 = 0x081C2C
    var secondaryBackground: UInt32 = 0x102D40
    var mapWater: UInt32 = 0x142C3D
    var mapLand: UInt32 = 0x203E46
    var header: UInt32 = 0xE6C94C
    var headerText: UInt32 = 0x081C2C
    var primaryText: UInt32 = 0x081C2C
    var warningText: UInt32 = 0x081C2C
    var primary: UInt32 = 0xF2DC62
    var secondary: UInt32 = 0x8AAFC0
    var aircraftType: UInt32 = 0x62D9EB
    var airline: UInt32 = 0xF2A0AA
    var route: UInt32 = 0xD8E99A
    var registration: UInt32 = 0xFFFFFF
    var live: UInt32 = 0x73D8A5
    var liveOnHeader: UInt32 = 0x0C6B43
    var delayedOnHeader: UInt32 = 0x9A5200
    var offlineOnHeader: UInt32 = 0xA3200B
    var warning: UInt32 = 0xFF795C
    var divider: UInt32 = 0x365363
    var green: UInt32 = 0x73D8A5
    var amber: UInt32 = 0xFFB84D
    var orange: UInt32 = 0xFF8A4C
    var grey: UInt32 = 0xA3B1B8
}

/// Multiples of 5.5 points keep the pixel font sharp on this screen.
struct FontSizes {
    var callsign = 44.0
    var large = 33.0
    var medium = 22.0
    var small = 16.5
    var tiny = 11.0
    var clock = 88.0
}
