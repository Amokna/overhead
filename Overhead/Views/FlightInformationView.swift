import SwiftUI

/// The right hand side: aircraft details, or the clock when nothing is overhead.
struct InformationPanel: View {
    @ObservedObject var model: RadarViewModel
    @ObservedObject var panel: Store<PanelContent>
    @ObservedObject var dataAge: Store<String?>
    let clock: Store<ClockContent>
    let height: CGFloat
    let isCompact: Bool

    init(model: RadarViewModel, height: CGFloat, isCompact: Bool) {
        self.model = model
        panel = model.panel; dataAge = model.dataAge; clock = model.clock
        self.height = height; self.isCompact = isCompact
    }

    var body: some View {
        switch panel.value {
        case .aircraft(let aircraft):
            FlightInformationView(content: aircraft, photos: model.photos, settings: model.settings, height: height, isCompact: isCompact) {
                model.page = .aircraftType(code: aircraft.typeCode, name: aircraft.model)
            }
                .opacity(dataAge.value == nil ? 1 : 0.62)
        case .idle(let idle):
            IdleView(state: .scanning(idle), clock: clock, isCompact: isCompact)
        case .connecting:
            IdleView(state: .connecting, clock: clock, isCompact: isCompact)
        case .noData:
            IdleView(state: .noData(age: dataAge.value), clock: clock, isCompact: isCompact)
        }
    }
}

struct FlightInformationView: View {
    @Environment(\.uiScale) private var k
    let content: AircraftPanel
    @ObservedObject var photos: PhotoStore
    let settings: UserSettings
    let height: CGFloat
    let isCompact: Bool
    let openType: () -> Void

    var body: some View {
        let rows = DashboardLayout.infoRows(height: height, showsRoute: settings.showsRoute, showsPhase: settings.showsPhase)
        VStack(spacing: 0) {
            name.frame(height: rows[0])
            Rule()
            Button(action: openType) { type.contentShape(Rectangle()) }.buttonStyle(.plain).frame(height: rows[1] - 1)
            if settings.showsRoute {
                Rule()
                route.frame(height: rows[2] - 1)
            }
            if settings.showsPhase {
                Rule()
                phase.frame(height: rows[3] - 1)
            }
            Rule()
            numbers.frame(height: rows[4] - 1)
        }
    }

    private var p: Palette { Theme.palette }
    private var s: FontSizes { Theme.sizes }
    /// Portrait has less height, so the biggest text steps down one size.
    private var large: Double { isCompact ? s.large - 5.5 : s.large }
    /// With the top bar off or small, the most important lines grow a step.
    private var isRoomy: Bool { !isCompact && height >= 280 * k }

    private var name: some View {
        HStack(spacing: 0) {
            callsign
            if settings.showsPhoto, let picture = content.photoPage.flatMap({ photos.pictures[$0] }) {
                Button(action: openType) {
                    Image(uiImage: picture.image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: (isCompact ? 80 : 96) * k)
                        .frame(maxHeight: .infinity)
                        .clipped()
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .onAppear { loadPhoto() }
        .onChange(of: content.photoPage) { _ in loadPhoto() }
        .onChange(of: settings.showsPhoto) { _ in loadPhoto() }
    }

    private func loadPhoto() { if settings.showsPhoto { photos.load(content.photoPage) } }

    private var callsign: some View {
        VStack(alignment: .leading, spacing: 0) {
            Line(content.callsign, isCompact ? s.large : isRoomy ? s.callsign + 5.5 : s.callsign, p.primary, height: isCompact ? 34 : isRoomy ? 50 : 46)
            Line(content.airline, s.small, p.airline, height: 18)
        }
        .leading()
    }

    private var type: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Line(content.typeCode, s.medium, p.aircraftType, height: isCompact ? 21 : 25)
                Spacer(minLength: 0)
                Line(content.registration, s.medium, p.registration, height: isCompact ? 21 : 25)
            }
            HStack(spacing: 8) {
                Line(content.model, s.small, p.aircraftType, height: isCompact ? 16 : 18)
                Spacer(minLength: 0)
                Line("TAP FOR INFO", s.tiny, p.secondary, height: 14)
            }
        }
        .leading()
    }

    @ViewBuilder private var route: some View {
        if let route = content.route {
            VStack(alignment: .leading, spacing: 0) {
                Line(route, isRoomy ? large + 5.5 : large, p.route, height: isCompact ? 30 : isRoomy ? 41 : 36)
                Line(content.cities, s.tiny, p.route, height: 14)
            }
            .leading()
        } else {
            Line(content.isRoutePending ? "FINDING ROUTE" : "ROUTE UNKNOWN", s.medium, p.grey, height: 30).leading()
        }
    }

    private var phase: some View {
        HStack(spacing: 8) {
            Line(content.phase.rawValue, isRoomy ? s.medium + 5.5 : s.medium, content.phase.colour(in: p), height: 26)
            Spacer(minLength: 0)
            Line("EST. PHASE", s.tiny, p.secondary, height: 14)
        }
        .leading()
    }

    private var numbers: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                value(content.altitude, content.altitudeUnit)
                Line(content.verticalRate, s.small, p.secondary, height: isCompact ? 18 : 22)
            }
            .leading()
            .frame(width: 162 * k)
            Color(hex: p.divider).frame(width: 1)
            VStack(alignment: .leading, spacing: 0) {
                value(content.speed, content.speedUnit)
                Line(content.distance, s.small, p.secondary, height: isCompact ? 18 : 22)
            }
            .leading()
        }
    }

    private func value(_ number: String, _ unit: String) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 8) {
            Line(number, large, p.primary, height: isCompact ? 28 : 38)
            if !unit.isEmpty { Line(unit, s.small, p.primary, height: isCompact ? 28 : 38) }
        }
    }
}

private extension View {
    func leading() -> some View {
        padding(.horizontal, 10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
