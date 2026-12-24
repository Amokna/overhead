import Foundation

/// Anything that can list the aircraft around a point. Add a provider by adding a type.
protocol AircraftDataProvider {
    /// Shown in the footer. Providers ask to be credited.
    var name: String { get }
    /// The fastest rate the provider's published limits allow for a display that never sleeps.
    var minimumInterval: TimeInterval { get }
    func aircraft(near centre: Coordinate, radiusKm: Double) async throws -> [AircraftReport]
}

enum ProviderKind {
    /// 1 request per second allowed, personal use, credit required.
    case adsbFi
    /// 500 requests per day allowed, so it can only refresh about every three minutes.
    case adsbLol
}

enum FetchError: Error, Equatable {
    case rateLimited(retryAfter: TimeInterval?)
    case badStatus(Int)
    case invalidData
    /// No answer. The number is Apple's reason, such as -1202 for a certificate it doesn't trust.
    case unreachable(Int = 0)

    /// Short enough for one line on the status screen.
    var explanation: String {
        switch self {
        case .rateLimited: return "ASKED TO SLOW DOWN"
        case .badStatus(let code): return "SERVER ERROR \(code)"
        case .invalidData: return "UNREADABLE ANSWER"
        case .unreachable(let code) where (-1206 ... -1200).contains(code): return "CERTIFICATE REFUSED (\(code))"
        case .unreachable(let code): return code == 0 ? "NO CONNECTION" : "NO CONNECTION (\(code))"
        }
    }
}

struct HTTPResult {
    var data: Data
    var status: Int
    var retryAfter: String?
}

/// The only door to the network, so tests can stand in for it.
protocol HTTPClient {
    func get(_ url: URL) async throws -> HTTPResult
}
