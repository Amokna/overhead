import SwiftUI

struct PortraitDashboard: View {
    @ObservedObject var model: RadarViewModel
    let layout: DashboardLayout

    var body: some View {
        VStack(spacing: 0) {
            if layout.header > 0 {
                HeaderView(status: model.status, title: nil, radiusKm: nil, isSmall: model.configuration.headerSize == .small, open: { model.page = $0 })
                    .frame(height: layout.header)
                    .zIndex(1)
            }
            RadarPanel(model: model)
                .overlay(snow)
                .frame(width: layout.map.width, height: layout.map.height)
                .clipped()
            Rule()
            InformationPanel(model: model, height: layout.info.height - 1, isCompact: true)
                .frame(width: layout.info.width, height: layout.info.height - 1)
            FooterView(status: model.status, source: model.provider.name, isCompact: true, menu: layout.header > 0 ? nil : { model.page = .settings })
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
