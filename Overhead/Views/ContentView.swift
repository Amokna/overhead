import SwiftUI

struct ContentView: View {
    @ObservedObject var model: RadarViewModel

    var body: some View {
        GeometryReader { screen in
            let layout = DashboardLayout(size: screen.size)
            ZStack {
                Color(hex: Theme.palette.background)
                if layout.isLandscape {
                    LandscapeDashboard(model: model, layout: layout)
                } else {
                    PortraitDashboard(model: model, layout: layout)
                }
                if model.isNight {
                    Color.black.opacity(model.configuration.nightDimming)
                }
            }
        }
        .ignoresSafeArea()
        .statusBar(hidden: true)
        .preferredColorScheme(.dark)
        .allowsHitTesting(false)
    }
}
