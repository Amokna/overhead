// swift-tools-version:5.9
// Runs the logic tests on a Mac or Linux with `swift test`. The iPhone app is built from project.yml.
import PackageDescription

let package = Package(
    name: "Overhead",
    platforms: [.macOS(.v12)],
    targets: [
        .target(
            name: "Overhead", path: "Overhead",
            exclude: ["Resources", "Assets.xcassets", "Info.plist", "OverheadApp.swift",
                      "ViewModels/RadarViewModel.swift", "Services/BrightnessService.swift",
                      "Services/NetworkMonitor.swift", "Services/URLSessionClient.swift",
                      "Views/ContentView.swift", "Views/LandscapeDashboard.swift", "Views/PortraitDashboard.swift",
                      "Views/RadarMapView.swift", "Views/AircraftAnnotationView.swift", "Views/RadarOverlay.swift",
                      "Views/FlightInformationView.swift", "Views/HeaderView.swift", "Views/FooterView.swift",
                      "Views/IdleView.swift", "Views/Theme.swift", "Views/PageView.swift", "Views/SettingsView.swift",
                      "Views/LocationView.swift", "Views/HelpView.swift", "Views/ColoursView.swift", "Views/ChristmasView.swift", "Views/AircraftTypeView.swift", "Services/LocationFinder.swift", "Services/PhotoStore.swift", "Services/ChristmasMusic.swift"],
            swiftSettings: [.define("SIMULATION")]),
        .testTarget(name: "OverheadTests", dependencies: ["Overhead"], path: "Tests")
    ]
)
