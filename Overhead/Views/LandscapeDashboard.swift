import SwiftUI

struct LandscapeDashboard: View {
    @ObservedObject var model: RadarViewModel
    let layout: DashboardLayout

    var body: some View {
        VStack(spacing: 0) {
            HeaderView(status: model.status, title: "OVERHEAD TRACKER", radiusKm: model.configuration.radarRadiusKm, open: { model.page = $0 })
                .frame(height: layout.header)
                .zIndex(1) // its buttons reach a little below the strip
            HStack(spacing: 0) {
                RadarPanel(model: model)
                    .frame(width: layout.map.width, height: layout.map.height)
                Color(hex: Theme.palette.divider).frame(width: 1)
                InformationPanel(model: model, height: layout.info.height, isCompact: false)
                    .frame(width: layout.info.width - 1, height: layout.info.height)
            }
            FooterView(status: model.status, source: model.provider.name, isCompact: false)
                .frame(height: layout.footer)
        }
    }
}
