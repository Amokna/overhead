import Foundation

/// Looks up routes by callsign at adsbdb.com, only for aircraft being shown, and remembers them.
/// Kept in memory only: the app runs for weeks, and routes go out of date anyway.
actor RouteLookupService {
    enum Answer: Equatable { case found(FlightRoute), notListed }

    private struct Entry { var answer: Answer?; var expires: Date }
    private let client: HTTPClient
    private var cache: [String: Entry] = [:]
    private var running: Set<String> = []
    static let foundLifetime: TimeInterval = 12 * 3600
    static let notListedLifetime: TimeInterval = 3 * 3600
    static let retryAfterFailure: TimeInterval = 120
    static let maximumEntries = 400

    init(client: HTTPClient) { self.client = client }

    /// Airline callsigns look like ACA103. Registrations have no published route, so don't ask.
    static func hasPublishedRoute(_ callsign: String) -> Bool {
        callsign.range(of: "^[A-Z]{3}[0-9][0-9A-Z]{0,4}$", options: .regularExpression) != nil
    }

    /// Nil means "don't know yet", for example because the network is down.
    func route(for callsign: String, now: Date = Date()) async -> Answer? {
        guard Self.hasPublishedRoute(callsign) else { return .notListed }
        if let entry = cache[callsign], entry.expires > now { return entry.answer }
        guard !running.contains(callsign), let url = URL(string: "https://api.adsbdb.com/v0/callsign/\(callsign)") else { return nil }
        running.insert(callsign)
        defer { running.remove(callsign) }
        var entry = Entry(answer: nil, expires: now.addingTimeInterval(Self.retryAfterFailure))
        if let result = try? await client.get(url) {
            if result.status == 404 {
                entry = Entry(answer: .notListed, expires: now.addingTimeInterval(Self.notListedLifetime))
            } else if result.status == 429 {
                let wait = RefreshPolicy.seconds(fromRetryAfter: result.retryAfter, now: now) ?? 600
                entry.expires = now.addingTimeInterval(max(wait, Self.retryAfterFailure))
            } else if result.status == 200, let route = Self.decode(result.data) {
                entry = Entry(answer: .found(route), expires: now.addingTimeInterval(Self.foundLifetime))
            }
        }
        if cache.count >= Self.maximumEntries {
            cache = cache.filter { $0.value.expires > now }
            if cache.count >= Self.maximumEntries { cache.removeAll() }
        }
        cache[callsign] = entry
        return entry.answer
    }

    static func decode(_ data: Data) -> FlightRoute? {
        struct Reply: Decodable {
            struct Body: Decodable { var flightroute: Flight }
            struct Flight: Decodable { var airline: Airline?; var origin: Place; var destination: Place }
            struct Airline: Decodable { var name: String }
            struct Place: Decodable { var iata_code: String?; var icao_code: String?; var municipality: String?; var name: String?; var latitude: Double; var longitude: Double }
            var response: Body
        }
        guard let flight = try? JSONDecoder().decode(Reply.self, from: data).response.flightroute else { return nil }
        func stop(_ p: Reply.Place) -> FlightRoute.Stop? {
            let codes = [p.iata_code, p.icao_code].compactMap { $0 }.filter { !$0.isEmpty }
            guard let code = codes.first else { return nil }
            let city = [p.municipality, p.name].compactMap { $0 }.first { !$0.isEmpty } ?? code
            return .init(code: code.uppercased(), city: city.uppercased(), coordinate: Coordinate(latitude: p.latitude, longitude: p.longitude))
        }
        guard let origin = stop(flight.origin), let destination = stop(flight.destination), origin.code != destination.code else { return nil }
        return FlightRoute(origin: origin, destination: destination, airline: flight.airline?.name.uppercased())
    }
}
