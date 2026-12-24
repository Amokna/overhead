import Foundation

/// adsb.fi and adsb.lol, which answer in the same format.
struct AircraftAPIService: AircraftDataProvider {
    let kind: ProviderKind
    let client: HTTPClient

    var name: String {
        switch kind {
        case .adsbFi: return "ADSB.FI"
        case .adsbLol: return "ADSB.LOL"
        }
    }

    var minimumInterval: TimeInterval {
        switch kind {
        case .adsbFi: return 10
        case .adsbLol: return 180
        }
    }

    func url(near centre: Coordinate, radiusKm: Double) -> URL {
        // Two decimals is about a kilometre: enough for the search, without sending your address.
        let lat = String(format: "%.2f", centre.latitude), lon = String(format: "%.2f", centre.longitude)
        let miles = min(250, Int(Units.nauticalMiles(km: radiusKm + 1).rounded(.up)))
        switch kind {
        case .adsbFi: return URL(string: "https://opendata.adsb.fi/api/v3/lat/\(lat)/lon/\(lon)/dist/\(miles)")!
        case .adsbLol: return URL(string: "https://api.adsb.lol/v2/point/\(lat)/\(lon)/\(miles)")!
        }
    }

    func aircraft(near centre: Coordinate, radiusKm: Double) async throws -> [AircraftReport] {
        let result = try await client.get(url(near: centre, radiusKm: radiusKm))
        switch result.status {
        case 200: break
        case 429: throw FetchError.rateLimited(retryAfter: RefreshPolicy.seconds(fromRetryAfter: result.retryAfter, now: Date()))
        default: throw FetchError.badStatus(result.status)
        }
        do { return try AircraftResponse.reports(from: result.data, receivedAt: Date()) } catch { throw FetchError.invalidData }
    }
}
