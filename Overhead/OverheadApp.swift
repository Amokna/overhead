import SwiftUI

@main
struct OverheadApp: App {
    @StateObject private var model = RadarViewModel()
    @Environment(\.scenePhase) private var scenePhase

    /// Simulation builds can be opened at the iPhone SE's size on a given page, for screenshots.
    @ViewBuilder private var screen: some View {
        #if SIMULATION
        if let size = UserDefaults.standard.string(forKey: "screen") {
            ContentView(model: model)
                .frame(width: size == "portrait" ? 320 : 568, height: size == "portrait" ? 568 : 320)
                .onAppear { openPage(UserDefaults.standard.string(forKey: "page")) }
        } else {
            ContentView(model: model)
        }
        #else
        ContentView(model: model)
        #endif
    }

    #if SIMULATION
    private func openPage(_ name: String?) {
        switch name {
        case "help": model.page = .help
        case "settings": model.page = .settings
        case "colours": model.page = .colours
        case "off": model.change { $0.headerSize = .off; $0.overheadRadiusKm = 5 }
        case "small": model.change { $0.headerSize = .small; $0.theme = .green }
        case "daylight": model.change { $0.headerSize = .full; $0.theme = .daylight }
        case "location": model.page = .location
        case "type": model.page = .aircraftType(code: "B789", name: "BOEING 787-9")
        case "idle": model.change { $0.overheadRadiusKm = 1 }
        default: break
        }
    }
    #endif

    var body: some Scene {
        WindowGroup {
            screen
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
