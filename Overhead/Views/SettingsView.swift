import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: RadarViewModel

    var body: some View {
        let s = model.settings, onOff = [("SHOW", true), ("HIDE", false)]
        PageView("SETTINGS", close: { model.page = nil }) {
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    heading("LOCATION")
                    Paragraph(String(format: "NOW: %.3f, %.3f", model.observer.latitude, model.observer.longitude))
                    BoxButton(title: "CHANGE LOCATION") { model.page = .location }.padding(.vertical, 6)
                }
                Group {
                    heading("TIMING")
                    seconds("SWITCH AIRCRAFT EVERY", UserSettings.selectionChoices, s.selectionDuration) { v in model.change { $0.selectionDuration = v } }
                    ChoiceRow(title: "TAKE TURNS WHEN SEVERAL ARE OVERHEAD", choices: [("YES", true), ("NO", false)], current: s.cycles) { v in model.change { $0.cycles = v } }
                    seconds("GET NEW POSITIONS EVERY", UserSettings.refreshChoices, s.refreshInterval) { v in model.change { $0.refreshInterval = v } }
                }
                Group {
                    heading("DISTANCE")
                    kilometres("COUNTS AS OVERHEAD WITHIN", UserSettings.overheadChoices, s.overheadRadiusKm) { v in model.change { $0.overheadRadiusKm = v } }
                    kilometres("RADAR SHOWS UP TO", UserSettings.radarChoices, s.radarRadiusKm) { v in model.change { $0.radarRadiusKm = v } }
                }
                Group {
                    heading("LOOK")
                    ChoiceRow(title: "TOP BAR", choices: [("FULL", HeaderSize.full), ("SMALL", .small), ("OFF", .off)], current: s.headerSize) { v in model.change { $0.headerSize = v } }
                    if s.headerSize == .off { Paragraph("MENU MOVES TO THE BOTTOM RIGHT CORNER.", colour: Theme.palette.secondary) }
                    BoxButton(title: "CHANGE COLOURS") { model.page = .colours }.padding(.vertical, 6)
                    BoxButton(title: "HOW TO READ THIS") { model.page = .help }
                }
                Group {
                    heading("ON THE SCREEN")
                    ChoiceRow(title: "AIRCRAFT PHOTO", choices: onOff, current: s.showsPhoto) { v in model.change { $0.showsPhoto = v } }
                    ChoiceRow(title: "ROUTE", choices: onOff, current: s.showsRoute) { v in model.change { $0.showsRoute = v } }
                    ChoiceRow(title: "FLIGHT PHASE", choices: onOff, current: s.showsPhase) { v in model.change { $0.showsPhase = v } }
                    ChoiceRow(title: "RADAR RINGS", choices: onOff, current: s.showsRings) { v in model.change { $0.showsRings = v } }
                    ChoiceRow(title: "TRAIL BEHIND THE AIRCRAFT", choices: onOff, current: s.showsTrail) { v in model.change { $0.showsTrail = v } }
                    ChoiceRow(title: "AIRCRAFT ON THE GROUND", choices: onOff, current: s.showsGrounded) { v in model.change { $0.showsGrounded = v } }
                    ChoiceRow(title: "UNITS", choices: [("FEET, KNOTS", false), ("METRES, KM/H", true)], current: s.isMetric) { v in model.change { $0.isMetric = v } }
                }
                Group {
                    heading("STATUS")
                    Paragraph("POSITIONS (\(model.provider.name)): \(model.positionStatus)")
                    Paragraph("ONLINE ROUTES: \(model.routeStatus)")
                    Paragraph("BUILT-IN ROUTES: \(model.metadata.hasRoutes ? "READY" : "MISSING")")
                    BoxButton(title: "RESET SETTINGS") { model.change { $0 = UserSettings() } }.padding(.vertical, 10)
                    Paragraph("DATA: ADSB.FI, ADSB.LOL, ADSBDB.COM, VIRTUAL RADAR SERVER STANDING DATA, OURAIRPORTS, FAA. PHOTOS: WIKIPEDIA.", colour: Theme.palette.secondary)
                }
            }
        }
    }

    private func heading(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Line(text, Theme.sizes.medium, Theme.palette.primary, height: 30)
            Rule()
        }
        .padding(.top, 10)
    }

    private func seconds(_ title: String, _ choices: [Double], _ current: Double, _ pick: @escaping (Double) -> Void) -> some View {
        ChoiceRow(title: title, choices: choices.map { ($0 < 60 ? "\(Int($0))S" : "\(Int($0 / 60))M", $0) }, current: current, pick: pick)
    }

    private func kilometres(_ title: String, _ choices: [Double], _ current: Double, _ pick: @escaping (Double) -> Void) -> some View {
        ChoiceRow(title: title, choices: choices.map { ("\(Int($0))KM", $0) }, current: current, pick: pick)
    }
}
