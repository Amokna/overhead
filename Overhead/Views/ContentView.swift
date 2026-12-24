import SwiftUI

struct ContentView: View {
    @ObservedObject var model: RadarViewModel

    var body: some View {
        GeometryReader { screen in
            let layout = DashboardLayout(size: screen.size, headerSize: model.configuration.headerSize)
            ZStack {
                Color(hex: model.configuration.palette.background)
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
        }
        .ignoresSafeArea()
        .statusBar(hidden: true)
        .preferredColorScheme(.dark)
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
