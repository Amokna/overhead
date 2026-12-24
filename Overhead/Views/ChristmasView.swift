import SwiftUI

/// Square pixel snow, a few steps a second. Drawn in one go, so it costs an old phone very little.
struct SnowView: View {
    @Environment(\.uiScale) private var k
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: reduceMotion ? 3600 : 0.12)) { moment in
            Canvas { canvas, size in
                let t = moment.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 100_000)
                for i in 0..<30 {
                    let flake = Snow.flake(i, at: t, in: size, scale: k)
                    canvas.fill(Path(flake), with: .color(.white.opacity(0.75)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// A string of coloured bulbs that swap brightness every second.
struct LightsView: View {
    @ObservedObject var clock: Store<StatusBarContent>
    @Environment(\.uiScale) private var k

    var body: some View {
        let isOdd = (clock.value.time.last?.wholeNumberValue ?? 0) % 2
        Canvas { canvas, size in
            canvas.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: k)), with: .color(Color(hex: 0x35704C)))
            let colours: [UInt32] = [0xFF4B3E, 0xFFD56B, 0x5BD16A, 0x5AB8FF]
            for i in 0..<max(1, Int(size.width / (15 * k))) {
                let bulb = CGRect(x: (CGFloat(i) * 15 + 6) * k, y: k, width: 4 * k, height: 5 * k)
                canvas.fill(Path(bulb), with: .color(Color(hex: colours[i % 4]).opacity(i % 2 == isOdd ? 1 : 0.35)))
            }
        }
        .frame(height: 7 * k)
        .allowsHitTesting(false)
    }
}
