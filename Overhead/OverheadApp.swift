import SwiftUI

@main
struct OverheadApp: App {
    @StateObject private var model = RadarViewModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
                .onAppear { model.activate() }
                .onChange(of: scenePhase) { phase in
                    if phase == .active { model.activate() } else { model.deactivate(inBackground: phase == .background) }
                }
                // One-time setup: open overhead://location?lat=43.65&lon=-79.38&elev=100 in Safari.
                .onOpenURL { url in
                    if let location = ObserverLocation.parse(url) { model.move(to: location) }
                }
        }
    }
}
