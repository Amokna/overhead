import SwiftUI

/// The frame every page shares: a yellow title strip with a close button, and scrolling content.
struct PageView<Content: View>: View {
    let title: String
    let close: () -> Void
    let content: Content

    init(_ title: String, close: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.title = title; self.close = close; self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Line(title, Theme.sizes.small, Theme.palette.headerText, height: 44)
                Spacer(minLength: 8)
                Button(action: close) {
                    Line("CLOSE", Theme.sizes.small, Theme.palette.header, height: 44)
                        .padding(.horizontal, 16)
                        .background(Color(hex: Theme.palette.headerText))
                }
                .buttonStyle(.plain)
            }
            .padding(.leading, 12)
            .background(Color(hex: Theme.palette.header))
            ScrollView {
                content.padding(12).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Color(hex: Theme.palette.background))
    }
}

/// Text that wraps over several lines.
struct Paragraph: View {
    @Environment(\.uiScale) private var k
    let text: String
    let colour: UInt32
    init(_ text: String, colour: UInt32? = nil) { self.text = text; self.colour = colour ?? Theme.palette.registration }
    var body: some View {
        Text(verbatim: text)
            .font(Theme.font(Theme.sizes.small * Double(k)))
            .foregroundColor(Color(hex: colour))
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A sharp-cornered button, at least 44 points tall.
struct BoxButton: View {
    let title: String
    var isOn = false
    let action: () -> Void

    var body: some View {
        let p = Theme.palette
        Button(action: action) {
            Line(title, Theme.sizes.small, isOn ? p.primaryText : p.primary, height: 44)
                .padding(.horizontal, 10)
                .frame(minWidth: 44)
                .background(Color(hex: isOn ? p.primary : p.secondaryBackground))
        }
        .buttonStyle(.plain)
    }
}

/// One setting: a name, and a row of choices.
struct ChoiceRow<Value: Equatable>: View {
    let title: String
    let choices: [(String, Value)]
    let current: Value
    let pick: (Value) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Paragraph(title, colour: Theme.palette.secondary)
            HStack(spacing: 2) {
                ForEach(choices.indices, id: \.self) { i in
                    BoxButton(title: choices[i].0, isOn: choices[i].1 == current) { pick(choices[i].1) }
                }
            }
        }
        .padding(.vertical, 6)
    }
}
