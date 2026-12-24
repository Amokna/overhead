import Foundation

/// Decides when to ask for data next: steady when things work, backing off when they don't.
struct RefreshPolicy {
    var interval: TimeInterval
    var maximumBackoff: TimeInterval
    private(set) var failures = 0

    init(interval: TimeInterval, maximumBackoff: TimeInterval) {
        self.interval = interval
        self.maximumBackoff = max(maximumBackoff, interval)
    }

    mutating func succeeded() -> TimeInterval { failures = 0; return interval }

    mutating func failed(_ error: Error) -> TimeInterval {
        failures += 1
        let backoff = min(maximumBackoff, interval * pow(2, Double(min(failures - 1, 10))))
        // Being told to slow down always wins, even past our own maximum.
        if case FetchError.rateLimited(let retryAfter)? = error as? FetchError { return max(backoff, retryAfter ?? interval * 4) }
        return backoff
    }

    /// Retry-After is either a number of seconds or an HTTP date.
    static func seconds(fromRetryAfter value: String?, now: Date) -> TimeInterval? {
        guard let value = value?.trimmingCharacters(in: .whitespaces), !value.isEmpty else { return nil }
        if let seconds = Double(value), seconds.isFinite { return min(max(0, seconds), 86_400) }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier: "GMT")
        format.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return format.date(from: value).map { min(max(0, $0.timeIntervalSince(now)), 86_400) }
    }
}

enum LinkStatus: Equatable {
    case connecting, live, delayed, offline, simulated

    static func evaluate(now: Date, lastSuccess: Date?, started: Date, interval: TimeInterval, networkUp: Bool, offlineAfter: TimeInterval) -> LinkStatus {
        guard networkUp else { return .offline }
        let age = now.timeIntervalSince(lastSuccess ?? started)
        if age > max(offlineAfter, interval * 2) { return .offline }
        guard lastSuccess != nil else { return .connecting }
        return age > interval * 1.7 ? .delayed : .live
    }
}
