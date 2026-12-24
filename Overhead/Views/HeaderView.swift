import SwiftUI

struct HeaderView: View {
    @ObservedObject var status: Store<StatusBarContent>
    let title: String?
    let radiusKm: Double?
    let open: (Page) -> Void

    var body: some View {
        let p = Theme.palette, size = Theme.sizes.small
        HStack(spacing: 0) {
            if let title {
                Line(title, size, p.headerText, height: 20)
                Spacer(minLength: 4)
            }
            Line(status.value.time, size, p.headerText, height: 20)
            if let radiusKm {
                Spacer(minLength: 4)
                Line("\(Int(radiusKm)) KM", size, p.headerText, height: 20)
            }
            Spacer(minLength: 4)
            indicator
            button("HELP", .help)
            button("MENU", .settings).padding(.leading, 1)
        }
        .padding(.leading, 8)
        .frame(maxHeight: .infinity)
        .background(Color(hex: p.header))
    }

    private func button(_ title: String, _ page: Page) -> some View {
        Button { open(page) } label: {
            Line(title, Theme.sizes.small, Theme.palette.header, height: 20)
                .padding(.horizontal, 7)
                .frame(maxHeight: .infinity)
                .background(Color(hex: Theme.palette.headerText))
                .contentShape(Rectangle().inset(by: -9)) // easier to hit than it looks
        }
        .buttonStyle(.plain)
    }

    private var indicator: some View {
        let p = Theme.palette
        let (label, square, filled): (String, UInt32, UInt32?) = {
            switch status.value.link {
            case .live: return ("LIVE", p.liveOnHeader, nil)
            case .simulated: return ("SIM", p.liveOnHeader, nil)
            case .connecting: return ("WAIT", p.delayedOnHeader, nil)
            case .delayed: return ("LATE", 0xFFFFFF, p.delayedOnHeader)
            case .offline: return ("NO LINK", 0xFFFFFF, p.offlineOnHeader)
            }
        }()
        return HStack(spacing: 6) {
            Color(hex: square).frame(width: 9, height: 9)
            Line(label, Theme.sizes.small, filled == nil ? p.headerText : 0xFFFFFF, height: 20)
        }
        .padding(.horizontal, 8)
        .frame(maxHeight: .infinity)
        .background(filled.map { Color(hex: $0) } ?? Color.clear)
    }
}
