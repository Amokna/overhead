import SwiftUI
import UIKit

/// How much larger than the iPhone SE this screen is. Every size is given for the SE and multiplied.
private struct UIScaleKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }
extension EnvironmentValues {
    var uiScale: CGFloat {
        get { self[UIScaleKey.self] }
        set { self[UIScaleKey.self] = newValue }
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

extension Color {
    init(hex: UInt32) { self.init(UIColor(hex: hex)) }
}

enum Theme {
    /// Set from the settings. Views read it when they are drawn, so ContentView redraws them on a change.
    static var palette = UserSettings.load().applied().palette
    static let sizes = AppConfiguration.current.fontSizes
    /// The same scale for the map's own labels, and whether to dress up for Christmas.
    static var mapScale: CGFloat = 1
    static var isChristmas = UserSettings.load().theme == .christmas
    private static let fontName = "DepartureMono-Regular"

    static func uiFont(_ size: Double) -> UIFont {
        UIFont(name: fontName, size: CGFloat(size)) ?? .monospacedSystemFont(ofSize: CGFloat(size) * 0.95, weight: .medium)
    }

    static func font(_ size: Double) -> Font { Font(uiFont(size) as CTFont) }
}

/// One line of pixel text in a box of a fixed height, so rows never shift.
struct Line: View {
    let text: String
    let size: Double
    let colour: UInt32
    var height: CGFloat
    @Environment(\.uiScale) private var scale

    init(_ text: String, _ size: Double, _ colour: UInt32, height: CGFloat) {
        self.text = text; self.size = size; self.colour = colour; self.height = height
    }

    var body: some View {
        Text(verbatim: text)
            .font(Theme.font(size * Double(scale)))
            .foregroundColor(Color(hex: colour))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            // Shrink only when too wide. Without this, a tall font in a short row would shrink too.
            .fixedSize(horizontal: false, vertical: true)
            .frame(height: height * scale)
    }
}

struct Rule: View {
    var body: some View { Color(hex: Theme.palette.divider).frame(height: 1) }
}
