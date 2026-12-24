import XCTest
@testable import Overhead

final class GeometryTests: XCTestCase {
    func testKnownDistance() {
        let vancouver = Coordinate(latitude: 49.1939, longitude: -123.184)
        XCTAssertEqual(Geo.distanceKm(pearson, vancouver), 3345, accuracy: 15)
        XCTAssertEqual(Geo.distanceKm(pearson, pearson), 0)
    }

    func testBearingAndDestinationAgree() {
        for bearing in stride(from: 0.0, to: 360, by: 45) {
            let there = Geo.destination(from: pearson, bearing: bearing, distanceKm: 20)
            XCTAssertEqual(Geo.distanceKm(pearson, there), 20, accuracy: 0.001)
            XCTAssertEqual(cos((Geo.bearing(from: pearson, to: there) - bearing).radians), 1, accuracy: 0.0001)
        }
    }

    func testCompass() {
        XCTAssertEqual(Geo.compassPoint(0), "N"); XCTAssertEqual(Geo.compassPoint(359), "N"); XCTAssertEqual(Geo.compassPoint(226), "SW")
    }

    func testMovementStopsWhenDataIsOld() {
        let r = report(speed: 360, track: 90)
        func moved(_ s: TimeInterval) -> Double { Geo.distanceKm(r.coordinate, AircraftInterpolator.position(of: r, at: start.addingTimeInterval(s), limit: 30)) }
        XCTAssertEqual(moved(10), 1.852, accuracy: 0.01)
        XCTAssertEqual(moved(30), moved(600), accuracy: 0.0001)
        XCTAssertEqual(moved(-5), 0)
    }

    func testGroupedNumbers() {
        XCTAssertEqual(Units.grouped(850), "850"); XCTAssertEqual(Units.grouped(4_250), "4,250")
        XCTAssertEqual(Units.grouped(1_035_000), "1,035,000"); XCTAssertEqual(Units.grouped(-1_200), "-1,200"); XCTAssertEqual(Units.grouped(1_005), "1,005")
    }

    func testLocationLink() {
        let good = ObserverLocation.parse(URL(string: "overhead://location?lat=43.65&lon=-79.38&elev=100")!)
        XCTAssertEqual(good, ObserverLocation(latitude: 43.65, longitude: -79.38, elevationMetres: 100))
        for bad in ["overhead://location?lat=99&lon=1", "overhead://location?lat=43", "https://location?lat=43&lon=1", "overhead://other?lat=43&lon=1", "overhead://location?lat=nan&lon=1"] {
            XCTAssertNil(ObserverLocation.parse(URL(string: bad)!), bad)
        }
    }

    func testTypedCoordinates() {
        XCTAssertEqual(ObserverLocation.coordinates(in: "43.65, -79.38"), Coordinate(latitude: 43.65, longitude: -79.38))
        XCTAssertEqual(ObserverLocation.coordinates(in: "43.65 -79.38"), Coordinate(latitude: 43.65, longitude: -79.38))
        for place in ["Toronto", "10 King Street", "43.65", "99, 10", "1 2 3"] { XCTAssertNil(ObserverLocation.coordinates(in: place), place) }
    }

    func testLocationIsRemembered() {
        let defaults = UserDefaults(suiteName: "overhead-tests")!
        defaults.removePersistentDomain(forName: "overhead-tests")
        XCTAssertEqual(ObserverLocation.load(from: defaults), .defaultLocation)
        let home = ObserverLocation(latitude: 1, longitude: 2, elevationMetres: 3)
        home.save(to: defaults)
        XCTAssertEqual(ObserverLocation.load(from: defaults), home)
        defaults.removePersistentDomain(forName: "overhead-tests")
    }
}
