import Foundation

/// Plain HTTPS requests with firm timeouts, and nothing written to disk.
final class URLSessionClient: HTTPClient {
    private let session: URLSession

    init(timeout: TimeInterval) {
        let settings = URLSessionConfiguration.ephemeral
        settings.timeoutIntervalForRequest = timeout
        settings.timeoutIntervalForResource = timeout * 2
        settings.requestCachePolicy = .reloadIgnoringLocalCacheData
        settings.urlCache = nil
        settings.httpShouldSetCookies = false
        settings.httpAdditionalHeaders = ["User-Agent": "OverheadTracker/1.1 (https://github.com/Amokna/overhead)", "Accept": "*/*"]
        session = URLSession(configuration: settings)
    }

    func get(_ url: URL) async throws -> HTTPResult {
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse else { throw FetchError.invalidData }
            return HTTPResult(data: data, status: http.statusCode, retryAfter: http.value(forHTTPHeaderField: "Retry-After"))
        } catch let error as FetchError {
            throw error
        } catch {
            throw FetchError.unreachable((error as NSError).code)
        }
    }
}
