import Foundation

/// The route list built into the app: one line per flight number, in alphabetical order.
/// The file stays on disk and is searched in place, so it costs almost no memory.
struct BundledRoutes {
    private let data: Data

    init(data: Data) { self.data = data }

    init?(bundle: Bundle) {
        guard let url = bundle.url(forResource: "Routes", withExtension: "txt"), let data = try? Data(contentsOf: url, options: .alwaysMapped) else { return nil }
        self.data = data
    }

    /// ICAO airport codes in flying order, such as ["CYYZ", "KATL", "TJSJ"].
    func airports(for callsign: String) -> [String]? {
        let wanted = Array(callsign.utf8), comma = UInt8(ascii: ","), newline = UInt8(ascii: "\n")
        return data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) -> [String]? in
            var low = 0, high = bytes.count
            while low < high {
                // Step back from the middle to the start of its line.
                var start = (low + high) / 2
                while start > low, bytes[start - 1] != newline { start -= 1 }
                var comma1 = start
                while comma1 < high, bytes[comma1] != comma { comma1 += 1 }
                var end = comma1
                while end < bytes.count, bytes[end] != newline { end += 1 }
                let name = bytes[start..<comma1]
                if name.elementsEqual(wanted) {
                    return String(decoding: bytes[min(comma1 + 1, end)..<end], as: UTF8.self).split(separator: "-").map(String.init)
                }
                if name.lexicographicallyPrecedes(wanted) { low = end + 1 } else { high = start }
            }
            return nil
        }
    }
}
