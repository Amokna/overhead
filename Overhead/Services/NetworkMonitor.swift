import Foundation
import Network

/// Reports when the phone gains or loses its connection.
final class NetworkMonitor {
    private let monitor = NWPathMonitor()

    init(onChange: @escaping @MainActor (Bool) -> Void) {
        monitor.pathUpdateHandler = { path in
            let isUp = path.status == .satisfied
            Task { @MainActor in onChange(isUp) }
        }
        monitor.start(queue: DispatchQueue(label: "overhead.network"))
    }

    deinit { monitor.cancel() }
}
