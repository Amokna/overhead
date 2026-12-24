import SwiftUI

/// The text box sits at the top, clear of the keyboard, which covers most of this small screen.
struct LocationView: View {
    @Environment(\.uiScale) private var k
    @ObservedObject var model: RadarViewModel
    @StateObject private var finder = LocationFinder()
    @State private var text = ""

    var body: some View {
        let p = Theme.palette
        PageView("YOUR LOCATION", close: { model.page = nil }) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 2) {
                    TextField("", text: $text)
                        .font(Theme.font(Theme.sizes.small * Double(k)))
                        .foregroundColor(Color(hex: p.registration))
                        .disableAutocorrection(true)
                        .submitLabel(.search)
                        .onSubmit(search)
                        .padding(.horizontal, 10)
                        .frame(height: 44 * k)
                        .background(Color(hex: p.secondaryBackground))
                    BoxButton(title: "SET", isOn: true, action: search)
                }
                message
                Paragraph("TYPE A CITY, AN ADDRESS, OR COORDINATES LIKE 43.65, -79.38", colour: p.secondary)
                BoxButton(title: "USE THIS PHONE'S LOCATION") {
                    finder.usePhone { position, elevation in model.move(to: position, elevation: elevation) }
                }
                Paragraph(String(format: "NOW: %.4f, %.4f", model.observer.latitude, model.observer.longitude))
                Paragraph("SAVED ON THIS PHONE ONLY. THE FLIGHT DATA SERVICE SEES IT ROUNDED TO ABOUT 1 KM. APPLE LOOKS UP PLACES YOU TYPE.", colour: p.secondary)
            }
        }
    }

    private func search() {
        finder.search(text) { position, elevation in model.move(to: position, elevation: elevation) }
    }

    @ViewBuilder private var message: some View {
        switch finder.state {
        case .idle: EmptyView()
        case .working: Paragraph("LOOKING...", colour: Theme.palette.amber)
        case .failed(let text): Paragraph(text, colour: Theme.palette.warning)
        case .found(let text): Paragraph(text, colour: Theme.palette.live)
        }
    }
}
