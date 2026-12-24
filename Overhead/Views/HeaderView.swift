import SwiftUI

struct HeaderView: View {
    @ObservedObject var status: Store<StatusBarContent>
    let title: String
    let radiusKm: Double?

    var body: some View {
        let p = Theme.palette, size = Theme.sizes.small
        HStack(spacing: 0) {
            Line(title, size, p.headerText, height: 20)
            Spacer(minLength: 4)
            Line(status.value.time, size, p.headerText, height: 20)
            if let radiusKm {
                Spacer(minLength: 4)
                Line("\(Int(radiusKm)) KM", size, p.headerText, height: 20)
            }
            Spacer(minLength: 4)
            indicator
        }
        .padding(.leading, 8)
        .frame(maxHeight: .infinity)
        .background(Color(hex: p.header))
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
