import XCTest
@testable import Overhead

final class RouteTests: XCTestCase {
    let reply = #"{"response":{"flightroute":{"callsign":"ACA103","airline":{"name":"Air Canada"},"origin":{"iata_code":"YYZ","icao_code":"CYYZ","municipality":"Toronto","name":"Pearson","latitude":43.6772,"longitude":-79.6306},"destination":{"iata_code":"YVR","icao_code":"CYVR","municipality":"Vancouver","name":"Vancouver","latitude":49.1939,"longitude":-123.184}}}}"#

    func testFoundRouteIsCached() async {
        let client = FakeClient([FakeClient.text(reply)]), service = RouteLookupService(client: client)
        let first = await service.route(for: "ACA103", now: start), second = await service.route(for: "ACA103", now: start.addingTimeInterval(3600))
        guard case .found(let route)? = first else { return XCTFail("no route") }
        XCTAssertEqual(route.origin.code, "YYZ"); XCTAssertEqual(route.destination.city, "VANCOUVER"); XCTAssertEqual(first, second); XCTAssertEqual(client.asked.count, 1)
        _ = await service.route(for: "ACA103", now: start.addingTimeInterval(13 * 3600))
        XCTAssertEqual(client.asked.count, 2)
    }

    func testMissingRouteIsRememberedForAWhile() async {
        let client = FakeClient([FakeClient.text("{}", status: 404)]), service = RouteLookupService(client: client)
        let answer = await service.route(for: "ACA999", now: start); _ = await service.route(for: "ACA999", now: start.addingTimeInterval(60))
        XCTAssertEqual(answer, .notListed); XCTAssertEqual(client.asked.count, 1)
    }

    func testFailureIsRetriedLater() async {
        let client = FakeClient([.failure(FetchError.unreachable), FakeClient.text(reply)]), service = RouteLookupService(client: client)
        let a = await service.route(for: "ACA103", now: start), b = await service.route(for: "ACA103", now: start.addingTimeInterval(30)), c = await service.route(for: "ACA103", now: start.addingTimeInterval(130))
        XCTAssertNil(a); XCTAssertNil(b); XCTAssertNotNil(c); XCTAssertEqual(client.asked.count, 2)
    }

    func testPrivateFlightsAreNotLookedUp() async {
        let client = FakeClient([FakeClient.text(reply)]), answer = await RouteLookupService(client: client).route(for: "CGABC", now: start)
        XCTAssertEqual(answer, .notListed); XCTAssertTrue(client.asked.isEmpty)
    }

    func testLandingSomewhereElseMeansTheRouteIsWrong() {
        let marseille = FlightRoute.Stop(code: "MRS", city: "MARSEILLE", coordinate: Coordinate(latitude: 43.4393, longitude: 5.2214))
        let montreal = FlightRoute.Stop(code: "YUL", city: "MONTREAL", coordinate: Coordinate(latitude: 45.4706, longitude: -73.7408))
        let route = FlightRoute(origin: marseille, destination: montreal)
        XCTAssertFalse(route.isPlausible(for: pearson, phase: .landing)); XCTAssertFalse(route.isPlausible(for: pearson, phase: .takeoff))
        XCTAssertTrue(route.isPlausible(for: montreal.coordinate, phase: .landing))
    }

    func testImplausibleRouteIsRejected() throws {
        let route = try XCTUnwrap(RouteLookupService.decode(Data(reply.utf8)))
        XCTAssertTrue(route.isPlausible(for: pearson)); XCTAssertFalse(route.isPlausible(for: Coordinate(latitude: 51.5, longitude: -0.4)))
    }
}
