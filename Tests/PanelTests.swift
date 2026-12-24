import XCTest
@testable import Overhead

final class PanelTests: XCTestCase {
    func panel(_ r: AircraftReport, route: RouteLookupService.Answer? = .notListed, kmh: Bool = false) -> AircraftPanel {
        PanelFormatter.panel(for: Aircraft(report: r), metadata: bundledMetadata().metadata(for: r), route: route, position: r.coordinate, observer: pearson, speedInKmh: kmh)
    }

    func testRequiredFields() {
        let p = panel(report(km: 3.5, altitude: 4_250, rate: 1_250))
        XCTAssertEqual([p.callsign, p.airline, p.typeCode, p.model, p.registration], ["ACA103", "AIR CANADA", "B789", "BOEING 787-9", "C-FVND"])
        XCTAssertEqual([p.altitude, p.altitudeUnit, p.verticalRate, p.speed, p.speedUnit, p.distance], ["4,250", "FT", "↑ +1,250 FPM", "240", "KT", "3.5 KM N"])
        XCTAssertNil(p.route)
        XCTAssertEqual(panel(report(), kmh: true).speed, "444"); XCTAssertEqual(panel(report(rate: -850)).verticalRate, "↓ -850 FPM"); XCTAssertEqual(panel(report()).verticalRate, "→ LEVEL")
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

    func testAges() { XCTAssertEqual(PanelFormatter.age(98), "01:38"); XCTAssertEqual(PanelFormatter.age(7_260), "2H 1M"); XCTAssertEqual(PanelFormatter.kilometres(11.94), "11.9 KM") }

    func testSimulationIsLabelled() async throws {
        let p = SimulatedProvider(); XCTAssertEqual(p.name, "SIMULATED")
        let list = try await p.aircraft(near: pearson, radiusKm: 30); XCTAssertEqual(list.count, 5)
    }
}
