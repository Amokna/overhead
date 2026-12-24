import XCTest
@testable import Overhead

final class RouteTests: XCTestCase {
    let adsbdb = #"{"response":{"flightroute":{"callsign":"ACA103","airline":{"name":"Air Canada"},"origin":{"iata_code":"YYZ","icao_code":"CYYZ","municipality":"Toronto","name":"Pearson","latitude":43.6772,"longitude":-79.6306},"destination":{"iata_code":"YVR","icao_code":"CYVR","municipality":"Vancouver","name":"Vancouver","latitude":49.1939,"longitude":-123.184}}}}"#
    let standing = #"{"callsign":"ACA103","_airports":[{"iata":"YYZ","icao":"CYYZ","location":"Toronto","name":"Pearson","lat":43.6772,"lon":-79.6306},{"iata":"YVR","icao":"CYVR","location":"Vancouver","name":"Vancouver","lat":49.1939,"lon":-123.184}]}"#

    /// Answers each service separately, so one can fail while the other works.
    final class TwoServices: HTTPClient {
        var standing: Result<HTTPResult, Error>, adsbdb: Result<HTTPResult, Error>
        private let lock = NSLock()
        private var count = 0
        var asked: Int { lock.lock(); defer { lock.unlock() }; return count }
        init(standing: Result<HTTPResult, Error>, adsbdb: Result<HTTPResult, Error>) { self.standing = standing; self.adsbdb = adsbdb }
        private func add() { lock.lock(); count += 1; lock.unlock() }
        func get(_ url: URL) async throws -> HTTPResult { add(); return try (url.host == "api.adsbdb.com" ? adsbdb : standing).get() }
    }
    let missing = FakeClient.text("{}", status: 404)

    func testFoundRouteIsCached() async {
        let client = TwoServices(standing: FakeClient.text(standing), adsbdb: FakeClient.text(adsbdb)), service = RouteLookupService(client: client)
        let first = await service.route(for: "ACA103", now: start), second = await service.route(for: "ACA103", now: start.addingTimeInterval(3600))
        guard case .found(let sources)? = first else { return XCTFail("no route") }
        XCTAssertEqual(sources.count, 2); XCTAssertEqual(sources[0][0].origin.code, "YYZ"); XCTAssertEqual(sources[0][0].destination.city, "VANCOUVER")
        XCTAssertEqual(first, second); XCTAssertEqual(client.asked, 2)
        _ = await service.route(for: "ACA103", now: start.addingTimeInterval(13 * 3600))
        XCTAssertEqual(client.asked, 4)
    }

    /// What the iPhone on iOS 15 ran into: one service refused, the other fine.
    func testOneBrokenServiceDoesNotHideTheRoute() async {
        let service = RouteLookupService(client: TwoServices(standing: FakeClient.text(standing), adsbdb: .failure(FetchError.unreachable(-1202))))
        let answer = await service.route(for: "ACA103", now: start), status = await service.status
        guard case .found(let sources)? = answer else { return XCTFail("no route") }
        XCTAssertEqual(sources.count, 1); XCTAssertEqual(status, "OK")
    }

    func testMissingRouteIsRememberedForAWhile() async {
        let client = TwoServices(standing: missing, adsbdb: missing), service = RouteLookupService(client: client)
        let answer = await service.route(for: "ACA999", now: start); _ = await service.route(for: "ACA999", now: start.addingTimeInterval(60))
        XCTAssertEqual(answer, .notListed); XCTAssertEqual(client.asked, 2)
    }

    func testFailureIsExplainedAndRetriedLater() async {
        let client = TwoServices(standing: .failure(FetchError.unreachable(-1202)), adsbdb: .failure(FetchError.unreachable(-1202))), service = RouteLookupService(client: client)
        let a = await service.route(for: "ACA103", now: start), b = await service.route(for: "ACA103", now: start.addingTimeInterval(30)), status = await service.status
        XCTAssertNil(a); XCTAssertNil(b); XCTAssertEqual(client.asked, 2); XCTAssertEqual(status, "CERTIFICATE REFUSED (-1202)")
        client.standing = FakeClient.text(standing)
        let c = await service.route(for: "ACA103", now: start.addingTimeInterval(130)); XCTAssertNotNil(c)
    }

    func testPrivateFlightsAreNotLookedUp() async {
        let client = TwoServices(standing: missing, adsbdb: missing), answer = await RouteLookupService(client: client).route(for: "CGABC", now: start)
        XCTAssertEqual(answer, .notListed); XCTAssertEqual(client.asked, 0)
    }

    func stop(_ code: String, _ lat: Double, _ lon: Double) -> FlightRoute.Stop { .init(code: code, city: code, coordinate: Coordinate(latitude: lat, longitude: lon)) }
    var yyz: FlightRoute.Stop { stop("YYZ", 43.6772, -79.6306) }
    var atl: FlightRoute.Stop { stop("ATL", 33.6367, -84.4281) }
    var sju: FlightRoute.Stop { stop("SJU", 18.4394, -66.0018) }

    func testImplausibleRouteIsRejected() throws {
        let route = try XCTUnwrap(RouteLookupService.decodeAdsbdb(Data(adsbdb.utf8))?.first)
        XCTAssertTrue(route.isPlausible(for: pearson)); XCTAssertFalse(route.isPlausible(for: Coordinate(latitude: 51.5, longitude: -0.4)))
        let prairie = Coordinate(latitude: 49, longitude: -100)
        XCTAssertTrue(route.isPlausible(for: prairie, phase: .cruising, track: 280)); XCTAssertFalse(route.isPlausible(for: prairie, phase: .cruising, track: 95))
    }

    func testLandingSomewhereElseMeansTheRouteIsWrong() {
        let route = FlightRoute(origin: stop("MRS", 43.4393, 5.2214), destination: stop("YUL", 45.4706, -73.7408))
        XCTAssertFalse(route.isPlausible(for: pearson, phase: .landing)); XCTAssertFalse(route.isPlausible(for: pearson, phase: .takeoff))
        XCTAssertTrue(route.isPlausible(for: route.destination.coordinate, phase: .landing))
    }

    func testPicksTheLegBeingFlown() {
        let legs = FlightRoute.legs(through: [yyz, atl, sju])
        XCTAssertEqual(legs.map { $0.origin.code + $0.destination.code }, ["YYZATL", "ATLSJU"])
        XCTAssertEqual(FlightRoute.best(in: [legs], position: Coordinate(latitude: 39, longitude: -82), phase: .cruising, track: 200)?.destination.code, "ATL")
        XCTAssertEqual(FlightRoute.best(in: [legs], position: Coordinate(latitude: 26, longitude: -75), phase: .cruising, track: 135)?.destination.code, "SJU")
        let wrong = FlightRoute(origin: stop("JFK", 40.64, -73.78), destination: stop("PHX", 33.43, -112))
        XCTAssertEqual(FlightRoute.best(in: [[wrong], legs], position: pearson, phase: .takeoff, track: 200)?.origin.code, "YYZ", "a wrong first source falls through to the next")
        XCTAssertNil(FlightRoute.best(in: [[wrong]], position: pearson, phase: .takeoff, track: 200))
    }

    func testBuiltInListSearch() {
        let list = BundledRoutes(data: Data("ACA1,CYYZ-RJTT\nACA10,RJAA-CYYZ\nACA100,CYVR-CYYZ\nACA7308,CYYZ-KATL-TJSJ\nWJA1,CYYC-CYYZ\n".utf8))
        XCTAssertEqual(list.airports(for: "ACA1"), ["CYYZ", "RJTT"]); XCTAssertEqual(list.airports(for: "ACA10"), ["RJAA", "CYYZ"])
        XCTAssertEqual(list.airports(for: "ACA7308"), ["CYYZ", "KATL", "TJSJ"]); XCTAssertEqual(list.airports(for: "WJA1"), ["CYYC", "CYYZ"])
        for absent in ["AAA1", "ACA", "ACA11", "ZZZ9", ""] { XCTAssertNil(list.airports(for: absent), absent) }
        XCTAssertNil(BundledRoutes(data: Data()).airports(for: "ACA1"))
    }

    func testRealBuiltInListWorksWithoutAnyNetwork() throws {
        let data = try XCTUnwrap(resource("Routes", "txt")), list = BundledRoutes(data: data)
        let lines = String(decoding: data, as: UTF8.self).split(separator: "\n")
        XCTAssertGreaterThan(lines.count, 500_000)
        for line in stride(from: 0, to: lines.count, by: 9_973).map({ lines[$0] }) + [lines[0], lines[lines.count - 1]] {
            let parts = line.split(separator: ",")
            XCTAssertEqual(list.airports(for: String(parts[0]))?.joined(separator: "-"), String(parts[1]))
        }
        let metadata = MetadataService(types: nil, airlines: nil, airports: resource("Airports"), routes: list, around: pearson)
        let leg = try XCTUnwrap(metadata.builtInRoute(for: "ACA103")?.first)
        XCTAssertEqual([leg.origin.code, leg.destination.code, leg.destination.city], ["YYZ", "YVR", "VANCOUVER"])
    }
}
