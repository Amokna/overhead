import Foundation
import XCTest
@testable import Overhead

let pearson = Coordinate(latitude: 43.6777, longitude: -79.6248)
let start = Date(timeIntervalSince1970: 1_800_000_000)

func resource(_ name: String, _ type: String = "json") -> Data? {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    return try? Data(contentsOf: root.appendingPathComponent("Overhead/Resources/\(name).\(type)"))
}

func bundledMetadata() -> MetadataService {
    MetadataService(types: resource("AircraftTypes"), airlines: resource("Airlines"), airports: resource("Airports"), around: pearson)
}

func report(_ hex: String = "c00001", km: Double = 3, bearing: Double = 0, altitude: Double? = 5_000, rate: Double? = 0, speed: Double? = 240,
            track: Double? = 90, ground: Bool = false, category: String? = "A3", callsign: String? = "ACA103", at date: Date = start) -> AircraftReport {
    AircraftReport(hex: hex, callsign: callsign, registration: "C-FVND", typeCode: "B789", category: category,
                   coordinate: Geo.destination(from: pearson, bearing: bearing, distanceKm: km), altitudeFeet: altitude, geometricAltitudeFeet: nil,
                   isOnGround: ground, groundSpeedKnots: speed, trackDegrees: track, verticalRateFpm: rate, positionDate: date)
}

/// Answers from a script instead of the internet, and counts the questions.
final class FakeClient: HTTPClient {
    var replies: [Result<HTTPResult, Error>]
    private(set) var asked: [URL] = []
    init(_ replies: [Result<HTTPResult, Error>]) { self.replies = replies }
    func get(_ url: URL) async throws -> HTTPResult {
        asked.append(url)
        return try (replies.count > 1 ? replies.removeFirst() : replies[0]).get()
    }
    static func text(_ body: String, status: Int = 200, retryAfter: String? = nil) -> Result<HTTPResult, Error> {
        .success(HTTPResult(data: Data(body.utf8), status: status, retryAfter: retryAfter))
    }
}
