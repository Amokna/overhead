import SwiftUI

/// Shown when no aircraft is overhead. An empty sky and a broken connection look different.
struct IdleView: View {
    enum State: Equatable {
        case scanning(IdlePanel)
        case connecting
        case noData(age: String?)
    }

    let state: State
    @ObservedObject var clock: Store<ClockContent>
    let isCompact: Bool

    var body: some View {
        let p = Theme.palette, s = Theme.sizes
        VStack(spacing: 0) {
            Line(title.0, s.medium, title.1, height: isCompact ? 32 : 45)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
            Rule()
            Line(clock.value.time, isCompact ? s.clock * 0.75 : s.clock, p.primary, height: isCompact ? 76 : 104)
                .frame(maxWidth: .infinity)
            Rule()
            Line(clock.value.date, s.small, p.aircraftType, height: isCompact ? 28 : 37)
                .frame(maxWidth: .infinity)
            Rule()
            details.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var title: (String, UInt32) {
        switch state {
        case .scanning: return ("SCANNING AIRSPACE", Theme.palette.live)
        case .connecting: return ("CONNECTING", Theme.palette.amber)
        case .noData: return ("NO DATA LINK", Theme.palette.warning)
        }
    }

    @ViewBuilder private var details: some View {
        switch state {
        case .scanning(let idle):
            HStack(spacing: 0) {
                figure("IN RADAR RANGE", "\(idle.aircraftInRange)")
                Color(hex: Theme.palette.divider).frame(width: 1)
                figure("CLOSEST", idle.closest ?? "NONE")
            }
        case .connecting:
            figure("STATUS", "WAITING FOR DATA")
        case .noData(let age):
            figure("LAST DATA", age.map { "\($0) AGO" } ?? "NONE YET")
        }
    }

    private func figure(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Line(label, Theme.sizes.tiny, Theme.palette.secondary, height: 14)
            Line(value, value.count > 4 ? Theme.sizes.medium : Theme.sizes.large, Theme.palette.registration, height: 36)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
