import XCTest
@testable import Overhead

final class SelectionTests: XCTestCase {
    typealias C = AircraftSelectionService.Candidate
    func plane(_ hex: String, _ km: Double, approaching: Bool = false, altitude: Double = 5_000) -> C {
        C(hex: hex, distanceKm: km, elevationAngle: nil, isApproaching: approaching, altitudeFeet: altitude)
    }
    func service(cycles: Bool = true) -> AircraftSelectionService { AircraftSelectionService(radiusKm: 5, duration: 25, cycles: cycles) }
    func at(_ s: TimeInterval) -> Date { start.addingTimeInterval(s) }

    func testPrefersCloseThenApproachingThenLow() {
        var s = service()
        XCTAssertEqual(s.choose(from: [plane("far", 4), plane("near", 1)], at: at(0)), "near")
        s = service(); XCTAssertEqual(s.choose(from: [plane("away", 3), plane("inbound", 3, approaching: true)], at: at(0)), "inbound")
        s = service(); XCTAssertEqual(s.choose(from: [plane("high", 3, altitude: 38_000), plane("low", 3, altitude: 3_000)], at: at(0)), "low")
    }

    func testNothingOverheadMeansNoSelection() {
        var s = service()
        XCTAssertNil(s.choose(from: [plane("far", 12)], at: at(0))); XCTAssertNil(s.choose(from: [], at: at(1)))
    }

    func testHoldsSelection() {
        var s = service()
        XCTAssertEqual(s.choose(from: [plane("a", 2), plane("b", 3)], at: at(0)), "a")
        XCTAssertEqual(s.choose(from: [plane("a", 3), plane("b", 2.5)], at: at(15)), "a")
    }

    func testMuchCloserAircraftInterrupts() {
        var s = service()
        XCTAssertEqual(s.choose(from: [plane("a", 4.5)], at: at(0)), "a")
        XCTAssertEqual(s.choose(from: [plane("a", 4.5), plane("b", 0.5)], at: at(5)), "b")
    }

    func testCyclesFairly() {
        var s = service(), seen: [String] = []
        for step in 0..<6 { seen.append(s.choose(from: [plane("a", 2), plane("b", 2.5), plane("c", 3)], at: at(Double(step) * 26))!) }
        XCTAssertEqual(seen, ["a", "b", "c", "a", "b", "c"])
        var fixed = service(cycles: false)
        for step in 0..<3 { XCTAssertEqual(fixed.choose(from: [plane("a", 2), plane("b", 2.5)], at: at(Double(step) * 26)), "a") }
    }

    func testReplacesAircraftThatLeaves() {
        var s = service()
        XCTAssertEqual(s.choose(from: [plane("a", 2), plane("b", 4)], at: at(0)), "a")
        XCTAssertEqual(s.choose(from: [plane("a", 5.3), plane("b", 4)], at: at(5)), "a", "a little past the edge is allowed")
        XCTAssertEqual(s.choose(from: [plane("a", 6), plane("b", 4)], at: at(10)), "b")
        XCTAssertNil(s.choose(from: [plane("b", 9)], at: at(15)))
    }

    func testDoesNotTradePlacesRapidly() {
        var s = service(), changes = 0, last: String?
        for t in 0..<24 {
            let aClose = t % 2 == 0
            let now = s.choose(from: [plane("a", aClose ? 0.5 : 4.5), plane("b", aClose ? 4.5 : 0.5)], at: at(Double(t)))
            if now != last { changes += 1; last = now }
        }
        XCTAssertLessThanOrEqual(changes, 2)
    }

    func testTappedAircraftIsShownThenLetGo() {
        var s = service()
        XCTAssertEqual(s.choose(from: [plane("a", 2), plane("far", 20)], at: at(0)), "a")
        s.pin("far", until: at(61))
        XCTAssertEqual(s.choose(from: [plane("a", 2), plane("far", 20)], at: at(1)), "far"); XCTAssertEqual(s.choose(from: [plane("a", 0.2), plane("far", 21)], at: at(60)), "far")
        XCTAssertEqual(s.choose(from: [plane("a", 2), plane("far", 22)], at: at(62)), "a")
        s.pin("gone", until: at(200)); XCTAssertEqual(s.choose(from: [plane("a", 2)], at: at(63)), "a")
    }

    func testCandidateGeometry() {
        let home = ObserverLocation(latitude: pearson.latitude, longitude: pearson.longitude, elevationMetres: 0)
        let r = report(km: 1, bearing: 0, altitude: 3_281, track: 180)
        let c = C(Aircraft(report: r), position: r.coordinate, observer: home)
        XCTAssertEqual(c.distanceKm, 1, accuracy: 0.001); XCTAssertEqual(c.elevationAngle ?? 0, 45, accuracy: 0.1); XCTAssertTrue(c.isApproaching)
    }
}
