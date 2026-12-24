import Foundation

/// Ready-made looks. Classic is whatever AppConfiguration.swift says.
enum ColourTheme: String, Codable, CaseIterable {
    case classic, green, amber, ice, red, daylight, christmas

    func palette(classic: Palette) -> Palette {
        var p = classic
        func set(_ background: UInt32, _ strip: UInt32, _ map: UInt32, _ header: UInt32, _ line: UInt32, _ primary: UInt32, _ secondary: UInt32, _ type: UInt32, _ airline: UInt32, _ route: UInt32, _ registration: UInt32) {
            p.background = background; p.secondaryBackground = strip; p.mapLand = map; p.header = header; p.divider = line
            p.primary = primary; p.secondary = secondary; p.aircraftType = type; p.airline = airline; p.route = route; p.registration = registration
        }
        switch self {
        case .classic: break
        case .green: set(0x04140A, 0x0B2615, 0x10331E, 0x3FCF6B, 0x1F5A34, 0x7CFF9B, 0x5FA874, 0xB6FFC4, 0x8FE3A6, 0xD2FFD9, 0xE9FFEE)
        case .amber: set(0x160D02, 0x2A1A06, 0x3A270C, 0xFFB000, 0x5C3F14, 0xFFC247, 0xB98A45, 0xFFD98A, 0xFF9E5E, 0xFFE3A6, 0xFFF3DC)
        case .ice: set(0x07121C, 0x10263A, 0x1B3A52, 0x7CC7F2, 0x2F5672, 0xD6EFFF, 0x86A9C0, 0x7FD8FF, 0xC3B8FF, 0xA8F0E4, 0xFFFFFF)
        case .red: set(0x120303, 0x240808, 0x2E0E0C, 0xB3261E, 0x5A1C18, 0xFF6B5E, 0xB5564E, 0xFF9A8A, 0xFF8370, 0xFFB3A6, 0xFFD2CA)
        case .daylight: set(0xF4F1E6, 0xE4DFCD, 0xD9D4C0, 0x1F4E6B, 0xB9B29C, 0x14303F, 0x55656D, 0x00627A, 0x9C2F47, 0x4C6B00, 0x101010)
        case .christmas: set(0x0A1F14, 0x133222, 0x1D4A30, 0xC62828, 0x35704C, 0xFFD56B, 0xA3CDB0, 0xFFFFFF, 0xFF8F85, 0xB9F6CA, 0xFFFFFF)
        }
        return p
    }
}

/// A line for the clock screen in the weeks before Christmas.
enum ChristmasCountdown {
    static func text(for date: Date, calendar: Calendar = .current) -> String? {
        let today = calendar.startOfDay(for: date), year = calendar.component(.year, from: today)
        guard let christmas = calendar.date(from: DateComponents(year: year, month: 12, day: 25)),
              let days = calendar.dateComponents([.day], from: today, to: christmas).day else { return nil }
        switch days {
        case 0: return "MERRY CHRISTMAS"
        case 1: return "1 SLEEP LEFT"
        case 2...30: return "\(days) SLEEPS LEFT"
        default: return nil
        }
    }
}

/// The parts of the display whose colour can be picked one by one.
enum ColourElement: String, CaseIterable {
    case header, background, footer, map, lines, primary, aircraftType, airline, registration, route, secondary

    var title: String {
        switch self {
        case .header: return "TOP BAR"
        case .background: return "BACKGROUND"
        case .footer: return "BOTTOM BAR AND BUTTONS"
        case .map: return "MAP TINT"
        case .lines: return "LINES"
        case .primary: return "CALLSIGN, ALTITUDE, SPEED"
        case .aircraftType: return "AIRCRAFT TYPE, OTHER AIRCRAFT"
        case .airline: return "AIRLINE"
        case .registration: return "REGISTRATION"
        case .route: return "ROUTE"
        case .secondary: return "SMALL PRINT"
        }
    }

    var path: WritableKeyPath<Palette, UInt32> {
        switch self {
        case .header: return \.header
        case .background: return \.background
        case .footer: return \.secondaryBackground
        case .map: return \.mapLand
        case .lines: return \.divider
        case .primary: return \.primary
        case .aircraftType: return \.aircraftType
        case .airline: return \.airline
        case .registration: return \.registration
        case .route: return \.route
        case .secondary: return \.secondary
        }
    }
}

/// Arithmetic on 0xRRGGBB colours.
enum Colours {
    static func luminance(_ colour: UInt32) -> Double {
        func channel(_ shift: UInt32) -> Double {
            let v = Double((colour >> shift) & 0xFF) / 255
            return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
    }

    /// 1 (the same) to 21 (black on white), as web accessibility rules measure it.
    static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        let x = luminance(a), y = luminance(b)
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    static func isLight(_ colour: UInt32) -> Bool { luminance(colour) > 0.3 }

    /// The colour itself when it can be read there, otherwise the same hue made lighter or darker.
    static func readable(_ colour: UInt32, on background: UInt32, minimum: Double = 3) -> UInt32 {
        let target: Double = contrast(0xFFFFFF, background) > contrast(0, background) ? 255 : 0
        var result = colour, step = 0.0
        while contrast(result, background) < minimum, step < 1 {
            step += 0.1
            result = [16, 8, 0].reduce(UInt32(0)) { sum, shift in
                let v = Double((colour >> UInt32(shift)) & 0xFF)
                return sum | (UInt32((v + (target - v) * min(step, 1)).rounded()) << UInt32(shift))
            }
        }
        return result
    }

    /// Text for a coloured box: the preferred colour if clear enough, or else black or white.
    static func text(on box: UInt32, preferring colour: UInt32) -> UInt32 {
        if contrast(colour, box) >= 4.5 { return colour }
        return contrast(0xFFFFFF, box) > contrast(0x000000, box) ? 0xFFFFFF : 0x000000
    }
}

extension Palette {
    /// Nobody can pick a combination that hides the text, and so the way back.
    func madeReadable() -> Palette {
        var p = self
        for path in [\Palette.primary, \.secondary, \.aircraftType, \.airline, \.route, \.registration, \.live, \.warning, \.green, \.amber, \.orange, \.grey] {
            p[keyPath: path] = Colours.readable(p[keyPath: path], on: p.background)
        }
        if min(Colours.contrast(p.secondary, p.secondaryBackground), Colours.contrast(p.primary, p.secondaryBackground)) < 2.5 { p.secondaryBackground = p.background }
        p.headerText = Colours.text(on: p.header, preferring: p.background)
        p.liveOnHeader = Colours.contrast(p.liveOnHeader, p.header) >= 2.5 ? p.liveOnHeader : p.headerText
        p.primaryText = Colours.text(on: p.primary, preferring: p.background)
        p.warningText = Colours.text(on: p.warning, preferring: p.background)
        return p
    }
}
