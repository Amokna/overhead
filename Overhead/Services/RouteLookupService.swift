import Foundation

/// Checks routes online for the aircraft on show, and remembers the answers.
/// The app already has a built-in list; this catches flights that are new or have changed.
/// Kept in memory only: the app runs for weeks, and routes go out of date anyway.
actor RouteLookupService {
    /// Legs from each source that had the flight, best source first.
    enum Answer: Equatable { case found([[FlightRoute]]), notListed }

    private struct Entry { var answer: Answer?; var expires: Date }
    private enum Reply { case legs([FlightRoute]), notListed, failed(FetchError) }
    private let client: HTTPClient
    private var cache: [String: Entry] = [:]
    private var running: Set<String> = []
    /// How the last online check went, for the status line in Settings.
    private(set) var status = "NOT USED YET"
    static let foundLifetime: TimeInterval = 12 * 3600
    static let notListedLifetime: TimeInterval = 3 * 3600
    static let retryAfterFailure: TimeInterval = 120
    static let maximumEntries = 400

    init(client: HTTPClient) { self.client = client }

    /// Airline callsigns look like ACA103. Registrations have no published route, so don't ask.
    static func hasPublishedRoute(_ callsign: String) -> Bool {
        callsign.range(of: "^[A-Z]{3}[0-9][0-9A-Z]{0,4}$", options: .regularExpression) != nil
    }

    /// Nil means "couldn't find out", for example because the network is down.
    func route(for callsign: String, now: Date = Date()) async -> Answer? {
        guard Self.hasPublishedRoute(callsign) else { return .notListed }
        if let entry = cache[callsign], entry.expires > now { return entry.answer }
        guard !running.contains(callsign) else { return nil }
        running.insert(callsign)
        defer { running.remove(callsign) }

        async let first = ask("https://vrs-standing-data.adsb.lol/routes/\(callsign.prefix(2))/\(callsign).json", decode: Self.decodeStandingData, now: now)
        async let second = ask("https://api.adsbdb.com/v0/callsign/\(callsign)", decode: Self.decodeAdsbdb, now: now)
        let replies = await [first, second]

        let found = replies.compactMap { reply -> [FlightRoute]? in if case .legs(let legs) = reply { return legs }; return nil }
        let failures = replies.compactMap { reply -> FetchError? in if case .failed(let error) = reply { return error }; return nil }
        status = failures.count < replies.count ? "OK" : failures[0].explanation
        var entry = Entry(answer: nil, expires: now.addingTimeInterval(Self.retryAfterFailure))
        if !found.isEmpty {
            entry = Entry(answer: .found(found), expires: now.addingTimeInterval(Self.foundLifetime))
        } else if failures.count < replies.count {
            entry = Entry(answer: .notListed, expires: now.addingTimeInterval(Self.notListedLifetime))
        } else if case .rateLimited(let wait) = failures[0] {
            entry.expires = now.addingTimeInterval(max(wait ?? 600, Self.retryAfterFailure))
        }
        if cache.count >= Self.maximumEntries {
            cache = cache.filter { $0.value.expires > now }
            if cache.count >= Self.maximumEntries { cache.removeAll() }
        }
        cache[callsign] = entry
        return entry.answer
    }

    private func ask(_ address: String, decode: (Data) -> [FlightRoute]?, now: Date) async -> Reply {
        guard let url = URL(string: address) else { return .notListed }
        do {
            let result = try await client.get(url)
            switch result.status {
            case 200: return decode(result.data).map { $0.isEmpty ? .notListed : .legs($0) } ?? .failed(.invalidData)
            case 404: return .notListed
            case 429: return .failed(.rateLimited(retryAfter: RefreshPolicy.seconds(fromRetryAfter: result.retryAfter, now: now)))
            default: return .failed(.badStatus(result.status))
            }
        } catch { return .failed(error as? FetchError ?? .unreachable()) }
    }

    static func decodeStandingData(_ data: Data) -> [FlightRoute]? {
        struct Reply: Decodable {
            struct Place: Decodable { var iata: String?; var icao: String?; var location: String?; var name: String?; var lat: Double; var lon: Double }
            var _airports: [Place]
        }
        guard let places = try? JSONDecoder().decode(Reply.self, from: data)._airports else { return nil }
        return FlightRoute.legs(through: places.map { stop([$0.iata, $0.icao], [$0.location, $0.name], $0.lat, $0.lon) })
    }

    static func decodeAdsbdb(_ data: Data) -> [FlightRoute]? {
        struct Reply: Decodable {
            struct Body: Decodable { var flightroute: Flight }
            struct Flight: Decodable { var airline: Airline?; var origin: Place; var destination: Place }
            struct Airline: Decodable { var name: String }
            struct Place: Decodable { var iata_code: String?; var icao_code: String?; var municipality: String?; var name: String?; var latitude: Double; var longitude: Double }
            var response: Body
        }
        guard let flight = try? JSONDecoder().decode(Reply.self, from: data).response.flightroute else { return nil }
        let stops = [flight.origin, flight.destination].map { stop([$0.iata_code, $0.icao_code], [$0.municipality, $0.name], $0.latitude, $0.longitude) }
        return FlightRoute.legs(through: stops, airline: flight.airline?.name.uppercased())
    }

    private static func stop(_ codes: [String?], _ names: [String?], _ latitude: Double, _ longitude: Double) -> FlightRoute.Stop? {
        guard let code = codes.compactMap({ $0 }).first(where: { !$0.isEmpty }) else { return nil }
        let city = names.compactMap { $0 }.first { !$0.isEmpty } ?? code
        return .init(code: code.uppercased(), city: city.uppercased(), coordinate: Coordinate(latitude: latitude, longitude: longitude))
    }
}
