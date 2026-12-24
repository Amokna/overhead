import SwiftUI

struct PortraitDashboard: View {
    let model: RadarViewModel
    let layout: DashboardLayout

    var body: some View {
        VStack(spacing: 0) {
            HeaderView(status: model.status, title: "OVERHEAD", radiusKm: nil)
                .frame(height: layout.header)
            RadarPanel(model: model)
                .frame(width: layout.map.width, height: layout.map.height)
            Rule()
            InformationPanel(model: model, height: layout.info.height - 1, isCompact: true)
                .frame(width: layout.info.width, height: layout.info.height - 1)
            FooterView(status: model.status, source: model.provider.name, isCompact: true)
                .frame(height: layout.footer)
        }
    }
}
