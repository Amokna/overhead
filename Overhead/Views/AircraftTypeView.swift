import SwiftUI

/// Opens when the aircraft type or photo is tapped.
struct AircraftTypeView: View {
    @Environment(\.uiScale) private var k
    let code: String
    let name: String
    let metadata: MetadataService
    @ObservedObject var photos: PhotoStore
    let close: () -> Void

    var body: some View {
        let p = Theme.palette, info = metadata.types[code]
        PageView(info?.name ?? name, close: close) {
            VStack(alignment: .leading, spacing: 10) {
                if let picture = info?.page.flatMap({ photos.pictures[$0] }) {
                    Image(uiImage: picture.image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: 200 * k, alignment: .leading)
                    Text(verbatim: "PHOTO OF THIS FAMILY: \(picture.credit), VIA WIKIPEDIA")
                        .font(Theme.font(Theme.sizes.tiny * Double(k)))
                        .foregroundColor(Color(hex: p.secondary))
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 12) {
                    Line(code, Theme.sizes.large, p.aircraftType, height: 40)
                    Line(info?.kind ?? "AIRCRAFT", Theme.sizes.small, p.airline, height: 40)
                }
                let facts = info?.facts ?? []
                ForEach(facts.indices, id: \.self) { i in
                    VStack(alignment: .leading, spacing: 2) {
                        Rule()
                        Line(facts[i][0], Theme.sizes.tiny, p.secondary, height: 16)
                        Line(facts[i][1], Theme.sizes.medium, p.primary, height: 28)
                    }
                }
                Paragraph(facts.isEmpty ? "SIZES FOR THIS TYPE ARE NOT LISTED." : "SIZES: US FEDERAL AVIATION ADMINISTRATION. SOME VERSIONS DIFFER.", colour: p.secondary)
            }
        }
        .onAppear { photos.load(info?.page) }
    }
}
