import SwiftUI

struct LandscapeDashboard: View {
    @ObservedObject var model: RadarViewModel
    let layout: DashboardLayout

    var body: some View {
        VStack(spacing: 0) {
            if layout.header > 0 {
                HeaderView(status: model.status, title: "OVERHEAD TRACKER", radiusKm: model.configuration.radarRadiusKm, isSmall: model.configuration.headerSize == .small, open: { model.page = $0 })
                    .frame(height: layout.header)
                    .zIndex(1) // its buttons reach a little below the strip
            }
            HStack(spacing: 0) {
                RadarPanel(model: model)
                    .overlay(snow)
                    .frame(width: layout.map.width, height: layout.map.height)
                    .clipped()
                Color(hex: Theme.palette.divider).frame(width: 1)
                InformationPanel(model: model, height: layout.info.height, isCompact: false)
                    .frame(width: layout.info.width - 1, height: layout.info.height)
            }
            FooterView(status: model.status, source: model.provider.name, isCompact: false, menu: layout.header > 0 ? nil : { model.page = .settings })
                .frame(height: layout.footer)
                .zIndex(1)
        }
        .overlay(lights, alignment: .top)
    }

    @ViewBuilder private var snow: some View { if model.isSnowing { SnowView() } }
    @ViewBuilder private var lights: some View {
        if model.isSnowing { LightsView(clock: model.status).padding(.top, layout.header) }
    }
}
