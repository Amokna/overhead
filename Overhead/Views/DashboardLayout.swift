import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// The proportions of the screen, kept apart from the drawing code so they can be tested.
struct DashboardLayout: Equatable {
    var isLandscape: Bool
    var header: CGFloat
    var map: CGSize
    var info: CGSize
    var footer: CGFloat

    init(size: CGSize) {
        isLandscape = size.width > size.height
        let h = size.height
        if isLandscape {
            header = (h * 0.08).rounded(); footer = (h * 0.07).rounded()
            let middle = h - header - footer, mapWidth = (size.width * 0.45).rounded()
            map = CGSize(width: mapWidth, height: middle)
            info = CGSize(width: size.width - mapWidth, height: middle)
        } else {
            header = (h * 0.07).rounded(); footer = (h * 0.05).rounded()
            let mapHeight = (h * 0.48).rounded()
            map = CGSize(width: size.width, height: mapHeight)
            info = CGSize(width: size.width, height: h - header - footer - mapHeight)
        }
    }

    /// Heights of the five rows of the aircraft panel: name, type, route, phase, numbers.
    static func infoRows(height: CGFloat) -> [CGFloat] {
        let shares: [CGFloat] = [70, 47, 55, 32, 68]
        var rows = shares.map { ($0 / 272 * height).rounded(.down) }
        rows[4] = height - rows[0...3].reduce(0, +)
        return rows
    }

    /// Departure Mono is 7 units wide on an 11 unit grid, so text width is simple arithmetic.
    static func width(of text: String, size: Double) -> Double { Double(text.count) * size * 7 / 11 }
}
