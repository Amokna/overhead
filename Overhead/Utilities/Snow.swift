import Foundation

/// Where each snowflake is at a given moment. No state to keep: the time alone decides.
enum Snow {
    static func flake(_ i: Int, at time: TimeInterval, in size: CGSize, scale: CGFloat) -> CGRect {
        let a = Double((i * 73 + 19) % 101) / 101, b = Double((i * 37 + 53) % 97) / 97
        let side = CGFloat(i % 3 == 0 ? 3 : 2) * scale
        let fall = 14 + 16 * b // points a second on the smallest screen
        let height = Double(size.height + side), width = Double(size.width)
        let y = (a * height + time * fall * Double(scale)).truncatingRemainder(dividingBy: height)
        let x = b * width + sin(time * 0.5 + a * 6.28) * 7 * Double(scale)
        return CGRect(x: CGFloat(x), y: CGFloat(y) - side, width: side, height: side)
    }
}
