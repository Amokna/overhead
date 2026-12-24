import SwiftUI

struct FooterView: View {
    @ObservedObject var status: Store<StatusBarContent>
    /// The provider asks to be credited by name and address, so this stays on screen.
    let source: String
    let isCompact: Bool
    /// Set when the top bar is off, so there is always a way into the settings.
    let menu: (() -> Void)?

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
                // Small screens with the top bar off need the room for the connection state.
                if !(isCompact && menu != nil) {
                    Spacer(minLength: 2)
                    item(isCompact ? s.updated : "UPD \(s.updated)")
                }
                if !isCompact || menu != nil {
                    Spacer(minLength: 2)
                    item(s.link == .offline ? "OFFLINE" : s.link == .delayed ? "DELAYED" : s.link == .connecting ? "CONNECTING" : s.link == .simulated ? "SIMULATED" : "ONLINE", isDown ? p.warning : p.live)
                }
                if let menu {
                    Button(action: menu) {
                        Line("MENU", Theme.sizes.tiny, p.primaryText, height: 14)
                            .padding(.horizontal, 10)
                            .frame(maxHeight: .infinity)
                            .background(Color(hex: p.primary))
                            .contentShape(Rectangle().inset(by: -12))
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, 8)
                }
            }
            .padding(.leading, 8)
            .padding(.trailing, menu == nil ? 8 : 0)
            .frame(maxHeight: .infinity)
        }
        .background(Color(hex: p.secondaryBackground))
    }

    private func item(_ text: String, _ colour: UInt32 = Theme.palette.secondary) -> some View {
        Line(text, Theme.sizes.tiny, colour, height: 14)
    }
}
