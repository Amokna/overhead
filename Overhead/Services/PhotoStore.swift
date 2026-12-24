import SwiftUI
import UIKit

/// Aircraft photos. Each is downloaded once, the first time it is needed, and kept in the
/// phone's cache folder, so even a display that runs for months asks for very little.
@MainActor
final class PhotoStore: ObservableObject {
    struct Picture { var image: UIImage; var credit: String }
    @Published private(set) var pictures: [String: Picture] = [:]

    private let source: PhotoSource
    private var busy: Set<String> = []
    private var retryAfter: [String: Date] = [:]
    private let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("AircraftPhotos")

    init(client: HTTPClient) { source = PhotoSource(client: client) }

    /// Safe to call often: it does nothing when the photo is here, on its way, or recently failed.
    func load(_ page: String?) {
        guard let page, pictures[page] == nil, !busy.contains(page), (retryAfter[page] ?? .distantPast) < Date() else { return }
        busy.insert(page)
        let source = source, name = String(page.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : "-" })
        let jpeg = folder.appendingPathComponent(name + ".jpg"), note = folder.appendingPathComponent(name + ".txt"), folder = folder
        Task {
            var picture = await Task.detached { () -> Picture? in
                guard let data = try? Data(contentsOf: jpeg), let image = UIImage(data: data), let credit = try? String(contentsOf: note, encoding: .utf8) else { return nil }
                return Picture(image: image, credit: credit)
            }.value
            var wait: TimeInterval = 24 * 3600 // no free photo: look again tomorrow
            if picture == nil {
                do {
                    let photo = try await source.photo(for: page), data = try await source.fetch(photo.image)
                    if let image = UIImage(data: data) {
                        picture = Picture(image: image, credit: photo.credit)
                        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                        try? data.write(to: jpeg)
                        try? photo.credit.write(to: note, atomically: true, encoding: .utf8)
                    }
                } catch is PhotoSource.Failure {
                } catch { wait = 600 }
            }
            busy.remove(page)
            if let picture {
                if pictures.count >= 16 { pictures = [:] } // keep memory small; the files remain
                pictures[page] = picture
            } else {
                retryAfter[page] = Date().addingTimeInterval(wait)
            }
        }
    }
}
