import XCTest
@testable import Overhead

final class TrackingTests: XCTestCase {
    func tracker() -> AircraftTracker { AircraftTracker(trailDuration: 90, staleAfter: 45, removeAfter: 90) }
    func at(_ s: TimeInterval) -> Date { start.addingTimeInterval(s) }

    func testGoesStaleThenExpires() {
        var t = tracker()
        t.update(with: [report()]) { _ in nil }
        t.expire(at: at(40)); XCTAssertFalse(t.isStale(t.aircraft["c00001"]!, at: at(40)))
        t.expire(at: at(50)); XCTAssertTrue(t.isStale(t.aircraft["c00001"]!, at: at(50))); XCTAssertTrue(t.aircraft["c00001"]!.trail.isEmpty)
        t.expire(at: at(91)); XCTAssertTrue(t.aircraft.isEmpty)
    }

    func testEmptyUpdateKeepsRecentAircraftUntilTheyExpire() {
        var t = tracker()
        t.update(with: [report()]) { _ in nil }; t.update(with: []) { _ in nil }; t.expire(at: at(15))
        XCTAssertEqual(t.aircraft.count, 1)
    }

    func testTrailIsLimitedAndIgnoresRepeats() {
        var t = tracker()
        for i in 0..<30 { t.update(with: [report(km: Double(i) / 10, at: at(Double(i) * 2))]) { _ in nil } }
        XCTAssertEqual(t.aircraft["c00001"]!.trail.count, AircraftTracker.maximumTrailPoints)
        let before = t.aircraft
        t.update(with: [report(km: 2.9, at: at(58))]) { _ in nil }
        XCTAssertEqual(t.aircraft, before)
    }

    func testWorksOutMissingVerticalRate() {
        var t = tracker()
        t.update(with: [report(altitude: 5_000, rate: nil)]) { _ in nil }
        t.update(with: [report(altitude: 5_500, rate: nil, at: at(15))]) { _ in nil }
        XCTAssertEqual(t.aircraft["c00001"]!.report.verticalRateFpm ?? 0, 2_000, accuracy: 1)
    }

    func testBackoffAndRecovery() {
        var p = RefreshPolicy(interval: 15, maximumBackoff: 300)
        XCTAssertEqual((0..<7).map { _ in p.failed(FetchError.unreachable()) }, [15, 30, 60, 120, 240, 300, 300])
        XCTAssertEqual(p.succeeded(), 15); XCTAssertEqual(p.failed(FetchError.badStatus(500)), 15)
        XCTAssertEqual(p.failed(FetchError.rateLimited(retryAfter: 900)), 900)
        XCTAssertEqual(p.failed(FetchError.rateLimited(retryAfter: nil)), 60)
    }

    func testRetryAfterFormats() {
        XCTAssertEqual(RefreshPolicy.seconds(fromRetryAfter: "120", now: start), 120)
        XCTAssertEqual(RefreshPolicy.seconds(fromRetryAfter: "Fri, 15 Jan 2027 08:01:00 GMT", now: start), 60)
        XCTAssertNil(RefreshPolicy.seconds(fromRetryAfter: "soon", now: start)); XCTAssertNil(RefreshPolicy.seconds(fromRetryAfter: nil, now: start))
    }

    func testLinkStatusNeverCallsOldDataLive() {
        func status(_ age: TimeInterval?, up: Bool = true, running: TimeInterval = 5) -> LinkStatus {
            LinkStatus.evaluate(now: at(1_000), lastSuccess: age.map { at(1_000 - $0) }, started: at(1_000 - running), interval: 15, networkUp: up, offlineAfter: 90)
        }
        XCTAssertEqual(status(10), .live); XCTAssertEqual(status(40), .delayed); XCTAssertEqual(status(120), .offline)
        XCTAssertEqual(status(5, up: false), .offline); XCTAssertEqual(status(nil), .connecting); XCTAssertEqual(status(nil, running: 200), .offline)
    }

    func testNightSchedule() {
        let day = DayTime(hour: 7, minute: 0), night = DayTime(hour: 22, minute: 0)
        func isNight(_ h: Int, _ m: Int = 0) -> Bool { DaySchedule.isNight(DayTime(hour: h, minute: m), dayStarts: day, nightStarts: night) }
        XCTAssertTrue(isNight(22)); XCTAssertTrue(isNight(3)); XCTAssertTrue(isNight(6, 59)); XCTAssertFalse(isNight(7)); XCTAssertFalse(isNight(21, 59))
        XCTAssertTrue(DaySchedule.isNight(DayTime(hour: 2, minute: 0), dayStarts: DayTime(hour: 9, minute: 0), nightStarts: DayTime(hour: 1, minute: 0)))
    }
}
