import SwiftUI

struct FooterView: View {
    @ObservedObject var status: Store<StatusBarContent>
    /// The provider asks to be credited by name and address, so this stays on screen.
    let source: String
    let isCompact: Bool

    var body: some View {
        let s = status.value, p = Theme.palette
        let isDown = s.link == .offline || s.link == .delayed
        VStack(spacing: 0) {
            Rule()
            HStack(spacing: 0) {
                item("AC \(s.index.map(String.init) ?? "-")/\(s.total)")
                Spacer(minLength: 2)
                item(isCompact ? source : "DATA \(source)")
                Spacer(minLength: 2)
                item("\(isDown ? "RETRY" : "NEXT") \(s.countdown < 10 ? "0" : "")\(s.countdown)S")
                Spacer(minLength: 2)
                item(isCompact ? s.updated : "UPD \(s.updated)")
                if !isCompact {
                    Spacer(minLength: 2)
                    item(s.link == .offline ? "OFFLINE" : s.link == .delayed ? "DELAYED" : s.link == .connecting ? "CONNECTING" : "ONLINE", isDown ? p.warning : p.live)
                }
            }
            .padding(.horizontal, 8)
            .frame(maxHeight: .infinity)
        }
        .background(Color(hex: p.secondaryBackground))
    }

    private func item(_ text: String, _ colour: UInt32 = Theme.palette.secondary) -> some View {
        Line(text, Theme.sizes.tiny, colour, height: 14)
    }
}
