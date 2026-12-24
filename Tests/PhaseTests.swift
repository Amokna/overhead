import XCTest
@testable import Overhead

final class PhaseTests: XCTestCase {
    let yyz = Airport(iata: "YYZ", icao: "CYYZ", name: "Pearson", city: "Toronto", coordinate: pearson, elevationFeet: 569)

    func estimate(_ r: AircraftReport, _ airport: Airport? = nil, after previous: FlightPhase = .unknown) -> FlightPhase {
        FlightPhaseService.estimate(r, airport: airport, previous: previous)
    }

    func testAirbornePhases() {
        XCTAssertEqual(estimate(report(altitude: 35_000)), .cruising)
        XCTAssertEqual(estimate(report(altitude: 12_000, rate: 1_800)), .climbing)
        XCTAssertEqual(estimate(report(altitude: 20_000, rate: -1_800), yyz), .descending)
        XCTAssertEqual(estimate(report(km: 25, altitude: 4_000, rate: -700), yyz), .approaching)
        XCTAssertEqual(estimate(report(km: 3, altitude: 1_100, rate: -700), yyz), .landing)
        XCTAssertEqual(estimate(report(km: 3, altitude: 1_500, rate: 2_000), yyz), .takeoff)
    }

    func testAirportElevationMatters() {
        var high = yyz; high.elevationFeet = 5_400
        let r = report(km: 3, altitude: 6_000, rate: -700)
        XCTAssertEqual(estimate(r, high), .landing)
        XCTAssertEqual(estimate(r, yyz), .approaching)
    }

    func testGroundPhases() {
        XCTAssertEqual(estimate(report(speed: 0, ground: true)), .onGround)
        XCTAssertEqual(estimate(report(speed: nil, ground: true)), .onGround)
        XCTAssertEqual(estimate(report(speed: 15, ground: true)), .taxiing)
        XCTAssertEqual(estimate(report(speed: 110, ground: true), after: .taxiing), .takeoff)
        XCTAssertEqual(estimate(report(speed: 110, ground: true), after: .landing), .landing)
        XCTAssertEqual(estimate(report(speed: 110, ground: true)), .unknown)
    }

    func testNoGuessingWithoutData() {
        XCTAssertEqual(estimate(report(altitude: nil, rate: nil)), .unknown)
        XCTAssertEqual(estimate(report(altitude: 5_000, rate: nil)), .unknown)
        XCTAssertEqual(estimate(report(altitude: 5_000, rate: 0, category: "A3")), .unknown)
        XCTAssertEqual(estimate(report(altitude: 2_400, rate: 0, category: "A1")), .cruising)
    }

    func testLiftOffIsNotCalledTaxiing() {
        var service = FlightPhaseService()
        _ = service.observe(report(km: 1, altitude: nil, speed: 15, ground: true), airport: yyz)
        XCTAssertEqual(service.phase, .taxiing)
        XCTAssertEqual(service.observe(report(km: 1, altitude: 925, rate: 0, speed: 149), airport: yyz), .takeoff)
        XCTAssertEqual(service.observe(report(km: 2, altitude: 1_150, rate: 0, speed: 178), airport: yyz), .takeoff)
    }

    func testOneOddReadingDoesNotChangePhase() {
        var service = FlightPhaseService()
        XCTAssertEqual(service.observe(report(altitude: 9_000, rate: 1_500), airport: nil), .climbing)
        XCTAssertEqual(service.observe(report(altitude: 9_200, rate: -900), airport: nil), .climbing)
        XCTAssertEqual(service.observe(report(altitude: 9_500, rate: 1_500), airport: nil), .climbing)
        XCTAssertEqual(service.observe(report(altitude: 9_300, rate: -900), airport: nil), .climbing)
        XCTAssertEqual(service.observe(report(altitude: 9_000, rate: -900), airport: nil), .descending)
    }
}
