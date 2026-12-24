import XCTest
@testable import Overhead

final class DecodingTests: XCTestCase {
    func decode(_ json: String) throws -> [AircraftReport] { try AircraftResponse.reports(from: Data(json.utf8), receivedAt: start) }

    func testFullAircraft() throws {
        let r = try XCTUnwrap(decode(#"{"ac":[{"hex":"C07FBF","flight":"WJA654  ","r":"C-GWJU","t":"B38M","desc":"BOEING 737 MAX 8","alt_baro":8300,"alt_geom":7950,"gs":215.5,"track":203.23,"baro_rate":-1472,"category":"A3","lat":43.8,"lon":-79.8,"seen_pos":2.5}]}"#).first)
        XCTAssertEqual(r.hex, "c07fbf"); XCTAssertEqual(r.callsign, "WJA654"); XCTAssertEqual(r.registration, "C-GWJU")
        XCTAssertEqual(r.altitudeFeet, 8300); XCTAssertEqual(r.geometricAltitudeFeet, 7950); XCTAssertEqual(r.verticalRateFpm, -1472)
        XCTAssertFalse(r.isOnGround); XCTAssertEqual(r.positionDate, start.addingTimeInterval(-2.5))
    }

    func testMissingFieldsStayUnknown() throws {
        let r = try XCTUnwrap(decode(#"{"ac":[{"hex":"abc123","lat":43.8,"lon":-79.8}]}"#).first)
        XCTAssertNil(r.callsign); XCTAssertNil(r.registration); XCTAssertNil(r.typeCode); XCTAssertNil(r.altitudeFeet)
        XCTAssertNil(r.groundSpeedKnots); XCTAssertNil(r.trackDegrees); XCTAssertFalse(r.isOnGround)
    }

    func testGroundAltitude() throws {
        let r = try XCTUnwrap(decode(#"{"ac":[{"hex":"abc123","lat":43.8,"lon":-79.8,"alt_baro":"ground"}]}"#).first)
        XCTAssertTrue(r.isOnGround); XCTAssertNil(r.altitudeFeet)
    }

    func testBadAircraftDoNotLoseGoodOnes() throws {
        let r = try decode(#"{"ac":[{"flight":"NOHEX"},{"hex":"nopos1"},null,7,{"hex":"abc123","lat":43.8,"lon":-79.8,"gs":"fast"},{"hex":"truck1","lat":43.6,"lon":-79.6,"category":"C2"}]}"#)
        XCTAssertEqual(r.map(\.hex), ["abc123"]); XCTAssertNil(r[0].groundSpeedKnots)
    }

    func testEmptySkyIsNotAnError() throws { XCTAssertEqual(try decode(#"{"ac":[]}"#), []) }

    func testInvalidResponsesThrow() {
        for bad in ["", "<html>busy</html>", "{}", #"{"error":"no"}"#, #"{"ac":null}"#, "[]"] { XCTAssertThrowsError(try decode(bad), bad) }
    }

    func testProviderErrors() async {
        func error(_ reply: Result<HTTPResult, Error>) async -> FetchError? {
            do { _ = try await AircraftAPIService(kind: .adsbFi, client: FakeClient([reply])).aircraft(near: pearson, radiusKm: 30); return nil } catch { return error as? FetchError }
        }
        let limited = await error(FakeClient.text("", status: 429, retryAfter: "60")), broken = await error(FakeClient.text("", status: 503))
        let garbage = await error(FakeClient.text("<html>")), empty = await error(FakeClient.text(#"{"ac":[]}"#))
        XCTAssertEqual(limited, .rateLimited(retryAfter: 60)); XCTAssertEqual(broken, .badStatus(503)); XCTAssertEqual(garbage, .invalidData); XCTAssertNil(empty)
    }

    func testRequestDoesNotSendExactLocation() {
        let service = AircraftAPIService(kind: .adsbFi, client: FakeClient([FakeClient.text("")]))
        let url = service.url(near: Coordinate(latitude: 43.653226, longitude: -79.383184), radiusKm: 30).absoluteString
        XCTAssertEqual(url, "https://opendata.adsb.fi/api/v3/lat/43.65/lon/-79.38/dist/17")
    }
}
