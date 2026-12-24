import SwiftUI

struct ContentView: View {
    @ObservedObject var model: RadarViewModel

    var body: some View {
        ZStack {
            // The colour runs under a notch or rounded corners; everything else stays clear of them.
            Color(hex: model.configuration.palette.background).ignoresSafeArea()
            display
        }
        .statusBar(hidden: true)
        .preferredColorScheme(.dark)
    }

    private var display: some View {
        GeometryReader { screen in
            let layout = DashboardLayout(size: screen.size, headerSize: model.configuration.headerSize)
            ZStack {
                if layout.isLandscape {
                    LandscapeDashboard(model: model, layout: layout).id(model.drawing)
                } else {
                    PortraitDashboard(model: model, layout: layout).id(model.drawing)
                }
                page
                if model.isNight {
                    Color.black.opacity(model.configuration.nightDimming).allowsHitTesting(false)
                }
            }
            .environment(\.uiScale, DashboardLayout.scale(for: screen.size))
        }
        .ignoresSafeArea(.keyboard)
    }

    @ViewBuilder private var page: some View {
        switch model.page {
        case .help?: HelpView { model.page = nil }
        case .settings?: SettingsView(model: model)
        case .colours?: ColoursView(model: model)
        case .location?: LocationView(model: model)
        case .aircraftType(let code, let name)?: AircraftTypeView(code: code, name: name, metadata: model.metadata, photos: model.photos) { model.page = nil }
        case nil: EmptyView()
        }
    }
}
