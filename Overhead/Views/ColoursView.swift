import SwiftUI
import UIKit

struct ColoursView: View {
    @ObservedObject var model: RadarViewModel

    var body: some View {
        let shown = model.settings.chosenPalette(), p = model.configuration.palette
        PageView("COLOURS", close: { model.page = nil }) {
            VStack(alignment: .leading, spacing: 8) {
                sample
                Paragraph("READY-MADE", colour: p.secondary)
                ForEach(Array(stride(from: 0, to: ColourTheme.allCases.count, by: 3)), id: \.self) { row in
                    HStack(spacing: 2) {
                        ForEach(ColourTheme.allCases[row..<min(row + 3, ColourTheme.allCases.count)], id: \.self) { theme in
                            BoxButton(title: theme.rawValue.uppercased(), isOn: model.settings.theme == theme && model.settings.colours.isEmpty) {
                                model.change { $0.theme = theme; $0.colours = [:] }
                            }
                        }
                    }
                }
                if model.settings.theme == .christmas {
                    ChoiceRow(title: "SNOW AND LIGHTS", choices: [("SHOW", true), ("HIDE", false)], current: model.settings.showsSnow) { v in model.change { $0.showsSnow = v } }
                    ChoiceRow(title: "MUSIC", choices: [("PLAY", true), ("OFF", false)], current: model.settings.playsMusic) { v in model.change { $0.playsMusic = v } }
                }
                Paragraph("YOUR OWN: TAP A COLOUR TO CHANGE IT", colour: p.secondary).padding(.top, 8)
                ForEach(ColourElement.allCases, id: \.self) { element in
                    ColorPicker(selection: binding(element, shown), supportsOpacity: false) {
                        Paragraph(element.title)
                    }
                    .frame(minHeight: 44)
                    Rule()
                }
                Paragraph("TEXT TOO CLOSE TO THE BACKGROUND IS MADE LIGHTER OR DARKER SO IT STAYS READABLE.", colour: p.secondary)
                BoxButton(title: "BACK TO CLASSIC") { model.change { $0.theme = .classic; $0.colours = [:] } }
                BoxButton(title: "ALL SETTINGS") { model.page = .settings }
            }
        }
    }

    private func binding(_ element: ColourElement, _ shown: Palette) -> Binding<Color> {
        Binding(
            get: { Color(hex: shown[keyPath: element.path]) },
            set: { colour in
                guard let hex = UIColor(colour).hex else { return }
                model.change { $0.colours[element.rawValue] = hex }
            })
    }

    /// A small piece of the display in the current colours.
    private var sample: some View {
        let p = model.configuration.palette, s = Theme.sizes
        return VStack(alignment: .leading, spacing: 0) {
            Line("OVERHEAD TRACKER", s.small, p.headerText, height: 24)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(hex: p.header))
            HStack(spacing: 14) {
                Line("ACA103", s.medium, p.primary, height: 30)
                Line("B789", s.medium, p.aircraftType, height: 30)
                Line("YYZ → YVR", s.medium, p.route, height: 30)
                Line("C-FVND", s.medium, p.registration, height: 30)
            }
            .padding(.horizontal, 8)
            Line("AIR CANADA", s.small, p.airline, height: 22).padding(.horizontal, 8)
            Color(hex: p.divider).frame(height: 1)
            Line("NEXT 12S", s.tiny, p.secondary, height: 18)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(hex: p.secondaryBackground))
        }
        .background(Color(hex: p.background))
    }
}

private extension UIColor {
    /// The nearest 0xRRGGBB, whatever kind of colour the picker returned.
    var hex: UInt32? {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard getRed(&r, green: &g, blue: &b, alpha: &a) else { return nil }
        return [r, g, b].reduce(UInt32(0)) { $0 << 8 | UInt32((min(max($1, 0), 1) * 255).rounded()) }
    }
}
