import XCTest
@testable import Overhead

final class PanelTests: XCTestCase {
    func panel(_ r: AircraftReport, route: RouteLookupService.Answer? = .notListed, kmh: Bool = false) -> AircraftPanel {
        PanelFormatter.panel(for: Aircraft(report: r), metadata: bundledMetadata().metadata(for: r), route: route, position: r.coordinate, observer: pearson, isMetric: kmh)
    }

    func testRequiredFields() {
        let p = panel(report(km: 3.5, altitude: 4_250, rate: 1_250))
        XCTAssertEqual([p.callsign, p.airline, p.typeCode, p.model, p.registration], ["ACA103", "AIR CANADA", "B789", "BOEING 787-9", "C-FVND"])
        XCTAssertEqual([p.altitude, p.altitudeUnit, p.verticalRate, p.speed, p.speedUnit, p.distance], ["4,250", "FT", "↑ +1,250 FPM", "240", "KT", "3.5 KM N"])
        XCTAssertNil(p.route)
        XCTAssertEqual(panel(report(), kmh: true).speed, "444"); XCTAssertEqual(panel(report(altitude: 10_000), kmh: true).altitude, "3,048"); XCTAssertEqual(panel(report(rate: -850)).verticalRate, "↓ -850 FPM"); XCTAssertEqual(panel(report()).verticalRate, "→ LEVEL")
    }

    func testNothingIsInvented() {
        let bare = AircraftReport(hex: "abc123", coordinate: pearson, isOnGround: false, positionDate: start)
        let p = panel(bare)
        XCTAssertEqual([p.callsign, p.typeCode, p.registration, p.altitude, p.speed, p.verticalRate], ["ABC123", "UNKNOWN", "UNKNOWN", "---", "---", "RATE UNKNOWN"])
        XCTAssertEqual(p.phase, .unknown)
    }

    func testBundledData() {
        let data = bundledMetadata()
        XCTAssertTrue(data.nearbyAirports.contains { $0.code == "YYZ" && $0.elevationFeet == 569 }); XCTAssertTrue(data.nearbyAirports.contains { $0.code == "YTZ" })
        XCTAssertEqual(data.nearestAirport(to: pearson)?.code, "YYZ")
        for (code, name) in ["B789": "BOEING 787-9", "A320": "AIRBUS A320", "B77W": "BOEING 777-300ER", "A359": "AIRBUS A350-900", "E75L": "EMBRAER E175"] {
            var r = report(); r.typeCode = code; XCTAssertEqual(data.metadata(for: r).model, name)
        }
        XCTAssertEqual(data.metadata(for: report(callsign: "FDX12")).shape, .cargo)
    }

    func testLayoutsFillBothOrientations() {
        let wide = DashboardLayout(size: CGSize(width: 568, height: 320)), tall = DashboardLayout(size: CGSize(width: 320, height: 568))
        XCTAssertEqual(wide.header + wide.map.height + wide.footer, 320); XCTAssertEqual(wide.map.width + wide.info.width, 568)
        XCTAssertEqual(tall.header + tall.map.height + tall.info.height + tall.footer, 568)
        for l in [wide, tall] { XCTAssertEqual(DashboardLayout.infoRows(height: l.info.height).reduce(0, +), l.info.height) }
        XCTAssertGreaterThanOrEqual(min(wide.map.width, wide.map.height), 25 * 2 * 4.8, "the 25 km ring must fit")
    }

    /// The longest realistic text must fit without shrinking on the 312 point panel.
    func testTextFitsTheFourInchScreen() {
        let f = FontSizes(), inner = 312.0 - 20
        func w(_ s: String, _ size: Double) -> Double { DashboardLayout.width(of: s, size: size) }
        XCTAssertLessThanOrEqual(w("ACA1234X", f.callsign), inner)
        XCTAssertLessThanOrEqual(w("UNKNOWN", f.medium) * 2, inner)
        XCTAssertLessThanOrEqual(w("YYZ → YVR", f.large), inner)
        XCTAssertLessThanOrEqual(w("ROUTE UNKNOWN", f.medium), inner)
        XCTAssertLessThanOrEqual(w("APPROACHING", f.medium) + w("EST. PHASE", f.tiny) + 10, inner)
        XCTAssertLessThanOrEqual(w("↑ +1,250 FPM", f.small), 152); XCTAssertLessThanOrEqual(w("35,000", f.large) + w(" FT", f.small), 162)
        XCTAssertLessThanOrEqual(w("22:10", f.clock), inner)
    }

    func testHiddenRowsGiveTheirSpaceAway() {
        for (route, phase) in [(true, false), (false, true), (false, false)] {
            let rows = DashboardLayout.infoRows(height: 272, showsRoute: route, showsPhase: phase)
            XCTAssertEqual(rows.reduce(0, +), 272); XCTAssertEqual(rows[2] > 0, route); XCTAssertEqual(rows[3] > 0, phase); XCTAssertGreaterThan(rows[0], 70)
        }
    }

    func testAircraftFacts() {
        let types = bundledMetadata().types
        XCTAssertEqual(types["B789"]?.facts.first, ["WINGSPAN", "60.1 M / 197 FT"]); XCTAssertEqual(types["B789"]?.kind, "LARGE AIRCRAFT")
        XCTAssertTrue(types["B789"]!.facts.contains(["ENGINES", "2 × JET"])); XCTAssertEqual(types["R44"]?.facts, [])
        XCTAssertTrue(types.values.allSatisfy { !($0.page ?? "").isEmpty })
    }

    func testSettingsSurviveAndStaySensible() throws {
        let defaults = UserDefaults(suiteName: "overhead-settings")!
        defaults.removePersistentDomain(forName: "overhead-settings")
        XCTAssertEqual(UserSettings.load(from: defaults), UserSettings())
        var s = UserSettings(); s.selectionDuration = 10; s.showsRoute = false; s.overheadRadiusKm = 25; s.radarRadiusKm = 10
        s.save(to: defaults); XCTAssertEqual(UserSettings.load(from: defaults), s)
        let c = s.applied()
        XCTAssertEqual(c.selectionDuration, 10); XCTAssertEqual(c.radarRadiusKm, 10); XCTAssertEqual(c.retrievalRadiusKm, 30, "zoomed in, the whole overhead area is still fetched"); XCTAssertEqual(c.ringDistancesKm, [2, 4, 6, 8, 10])
        let old = try JSONDecoder().decode(UserSettings.self, from: Data(#"{"selectionDuration":45,"cycles":"broken"}"#.utf8))
        XCTAssertEqual(old.selectionDuration, 45); XCTAssertEqual(old.cycles, UserSettings().cycles)
        defaults.removePersistentDomain(forName: "overhead-settings")
    }

    func testZoomGoesInStepsAndStopsAtTheEnds() {
        var s = UserSettings(); s.radarRadiusKm = 25
        XCTAssertEqual(s.zoomed(in: true), 10); XCTAssertEqual(s.zoomed(in: false), 50)
        s.radarRadiusKm = 5; XCTAssertNil(s.zoomed(in: true))
        s.radarRadiusKm = 100; XCTAssertNil(s.zoomed(in: false))
    }

    func testMusicBelongsToTheChristmasLookOnly() {
        var s = UserSettings()
        for theme in ColourTheme.allCases { s.theme = theme; XCTAssertEqual(s.wantsMusic, theme == .christmas) }
        s.theme = .christmas; s.playsMusic = false; XCTAssertFalse(s.wantsMusic)
        XCTAssertEqual(try? JSONDecoder().decode(UserSettings.self, from: JSONEncoder().encode(s)), s)
    }

    func testTopBarCanShrinkOrGo() {
        for size in [CGSize(width: 568, height: 320), CGSize(width: 320, height: 568)] {
            let layouts = HeaderSize.allCases.map { DashboardLayout(size: size, headerSize: $0) }
            XCTAssertEqual(layouts[2].header, 0); XCTAssertLessThan(layouts[1].header, layouts[0].header); XCTAssertGreaterThan(layouts[2].info.height, layouts[0].info.height)
            for l in layouts { XCTAssertEqual(l.header + l.footer + (l.isLandscape ? l.map.height : l.map.height + l.info.height), size.height) }
        }
    }

    func testScalesToEveryScreen() {
        func k(_ w: CGFloat, _ h: CGFloat) -> CGFloat { DashboardLayout.scale(for: CGSize(width: w, height: h)) }
        XCTAssertEqual(k(568, 320), 1); XCTAssertEqual(k(320, 568), 1)
        XCTAssertEqual(k(750, 369), 1.153, accuracy: 0.001); XCTAssertEqual(k(390, 763), 1.219, accuracy: 0.001); XCTAssertEqual(k(1180, 820), 2.077, accuracy: 0.001)
        for (w, h) in [(568, 320), (667, 375), (750, 369), (844, 390), (932, 430), (1024, 768), (1366, 1024), (320, 568), (375, 667), (390, 763), (430, 852), (820, 1180)] as [(CGFloat, CGFloat)] {
            let size = CGSize(width: w, height: h), l = DashboardLayout(size: size), s = k(w, h)
            // Everything that fits the SE must fit here once scaled.
            XCTAssertGreaterThanOrEqual(l.info.width, (l.isLandscape ? 312 : 320) * s - 1, "\(w)x\(h)"); XCTAssertGreaterThanOrEqual(l.info.height, (l.isLandscape ? 272 : 227) * s * 0.98, "\(w)x\(h)")
            XCTAssertEqual(l.header + l.footer + l.map.height + (l.isLandscape ? 0 : l.info.height), h, accuracy: 0.01)
        }
    }

    func testChristmasCountdown() {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        func text(_ month: Int, _ day: Int) -> String? { ChristmasCountdown.text(for: calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 23, minute: 59))!, calendar: calendar) }
        XCTAssertEqual(text(12, 24), "1 SLEEP LEFT"); XCTAssertEqual(text(12, 25), "MERRY CHRISTMAS"); XCTAssertEqual(text(12, 1), "24 SLEEPS LEFT")
        XCTAssertNil(text(12, 26)); XCTAssertNil(text(7, 1))
    }

    func testSnowStaysOnTheMap() {
        let size = CGSize(width: 256, height: 272)
        for i in 0..<30 { for t in stride(from: 0.0, to: 90_000, by: 1_234.5) {
            let f = Snow.flake(i, at: t, in: size, scale: 1)
            XCTAssertTrue(f.minY >= -3.1 && f.minY <= 272 && f.minX > -12 && f.minX < 268, "\(f)")
        } }
    }

    func testClassicColoursAreLeftAlone() {
        let p = Palette(), r = p.madeReadable()
        for e in ColourElement.allCases { XCTAssertEqual(r[keyPath: e.path], p[keyPath: e.path], e.rawValue) }
        XCTAssertEqual(r.headerText, p.headerText); XCTAssertEqual(r.liveOnHeader, p.liveOnHeader)
    }

    func testTextStaysReadableWhateverIsPicked() {
        func check(_ s: UserSettings, _ note: String) {
            let p = s.applied().palette
            for path in [\Palette.primary, \.secondary, \.aircraftType, \.airline, \.route, \.registration, \.green, \.amber, \.orange, \.grey, \.live, \.warning] { XCTAssertGreaterThanOrEqual(Colours.contrast(p[keyPath: path], p.background), 3, note) }
            XCTAssertGreaterThanOrEqual(Colours.contrast(p.headerText, p.header), 4.5, note); XCTAssertGreaterThanOrEqual(Colours.contrast(p.primaryText, p.primary), 4.5, note)
            XCTAssertGreaterThanOrEqual(Colours.contrast(p.primary, p.secondaryBackground), 2.5, note)
        }
        for theme in ColourTheme.allCases { var s = UserSettings(); s.theme = theme; check(s, theme.rawValue) }
        for one in [0x000000, 0xFFFFFF, 0x808080, 0xFF0000, 0x0000FF, 0xFFFF00, 0x00FF00, 0x777777] as [UInt32] {
            var s = UserSettings()
            for e in ColourElement.allCases { s.colours[e.rawValue] = one } // everything the same colour
            check(s, String(one, radix: 16))
        }
    }

    func testColourChoicesAreRemembered() throws {
        var s = UserSettings(); s.theme = .amber; s.colours = ["route": 0x123456]; s.headerSize = .off
        XCTAssertEqual(try JSONDecoder().decode(UserSettings.self, from: JSONEncoder().encode(s)), s)
        XCTAssertEqual(s.chosenPalette().route, 0x123456); XCTAssertEqual(s.chosenPalette().header, 0xFFB000)
        XCTAssertEqual(try JSONDecoder().decode(UserSettings.self, from: Data(#"{"theme":"purple"}"#.utf8)).theme, .classic)
    }

    func testPhotoCredit() {
        XCTAssertEqual(PhotoSource.fileName(in: Data(#"{"query":{"pages":[{"title":"X","pageimage":"A_b.jpg"}]}}"#.utf8)), "A_b.jpg")
        let photo = PhotoSource.photo(in: Data(##"{"query":{"pages":[{"imageinfo":[{"thumburl":"https://u.org/a.jpg","extmetadata":{"Artist":{"value":"<a href=\"#\">Ann &amp; Bo</a>"},"LicenseShortName":{"value":"CC BY-SA 4.0"}}}]}]}}"##.utf8))
        XCTAssertEqual(photo?.credit, "Ann & Bo, CC BY-SA 4.0")
        XCTAssertNil(PhotoSource.photo(in: Data(#"{"query":{"pages":[{"imageinfo":[{"thumburl":"https://u.org/a.jpg","extmetadata":{}}]}]}}"#.utf8)), "no licence, no photo")
        XCTAssertEqual(PhotoSource.pageURL("Boeing 777")?.host, "en.wikipedia.org")
    }

    func testAges() { XCTAssertEqual(PanelFormatter.age(98), "01:38"); XCTAssertEqual(PanelFormatter.age(7_260), "2H 1M"); XCTAssertEqual(PanelFormatter.kilometres(11.94), "11.9 KM") }

    func testSimulationIsLabelled() async throws {
        let p = SimulatedProvider(); XCTAssertEqual(p.name, "SIMULATED")
        let list = try await p.aircraft(near: pearson, radiusKm: 30); XCTAssertEqual(list.count, 5)
    }
}
