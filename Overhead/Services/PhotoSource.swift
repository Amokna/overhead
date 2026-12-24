import Foundation

/// Finds a freely licensed photo of a kind of aircraft through Wikipedia, with its credit.
struct PhotoSource {
    struct Photo: Codable, Equatable {
        var image: URL
        var credit: String
    }
    enum Failure: Error { case noPhoto }

    let client: HTTPClient

    static func pageURL(_ title: String) -> URL? {
        query(["prop": "pageimages", "piprop": "name", "pilicense": "free", "redirects": "1", "titles": title])
    }

    static func fileURL(_ file: String) -> URL? {
        query(["prop": "imageinfo", "iiprop": "url|extmetadata", "iiurlwidth": "500", "iiextmetadatafilter": "Artist|LicenseShortName", "titles": "File:" + file])
    }

    private static func query(_ items: [String: String]) -> URL? {
        var parts = URLComponents(string: "https://en.wikipedia.org/w/api.php")
        parts?.queryItems = (["action": "query", "format": "json", "formatversion": "2"].merging(items) { $1 }).sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        return parts?.url
    }

    func photo(for title: String) async throws -> Photo {
        guard let pageURL = Self.pageURL(title) else { throw Failure.noPhoto }
        guard let file = Self.fileName(in: try await fetch(pageURL)), let fileURL = Self.fileURL(file) else { throw Failure.noPhoto }
        // Without a licence and a name to credit, the photo isn't used.
        guard let photo = Self.photo(in: try await fetch(fileURL)) else { throw Failure.noPhoto }
        return photo
    }

    func fetch(_ url: URL) async throws -> Data {
        let result = try await client.get(url)
        guard result.status == 200 else { throw FetchError.badStatus(result.status) }
        return result.data
    }

    static func fileName(in data: Data) -> String? {
        struct Reply: Decodable { struct Query: Decodable { var pages: [Page] }; struct Page: Decodable { var pageimage: String? }; var query: Query }
        return (try? JSONDecoder().decode(Reply.self, from: data))?.query.pages.first?.pageimage
    }

    static func photo(in data: Data) -> Photo? {
        struct Reply: Decodable {
            struct Query: Decodable { var pages: [Page] }
            struct Page: Decodable { var imageinfo: [Info]? }
            struct Info: Decodable { var thumburl: URL; var extmetadata: Details }
            struct Details: Decodable { var Artist: Value?; var LicenseShortName: Value? }
            struct Value: Decodable { var value: String }
            var query: Query
        }
        guard let info = (try? JSONDecoder().decode(Reply.self, from: data))?.query.pages.first?.imageinfo?.first,
              info.thumburl.scheme == "https", let license = info.extmetadata.LicenseShortName.map({ plain($0.value) }), !license.isEmpty else { return nil }
        let artist = info.extmetadata.Artist.map { plain($0.value) } ?? ""
        return Photo(image: info.thumburl, credit: "\(artist.isEmpty ? "UNKNOWN AUTHOR" : String(artist.prefix(80))), \(license)")
    }

    /// Credits arrive as HTML; keep only the words.
    static func plain(_ html: String) -> String {
        var text = html.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        for (code, character) in ["&amp;": "&", "&quot;": "\"", "&#039;": "'", "&#39;": "'", "&nbsp;": " ", "&lt;": "<", "&gt;": ">"] { text = text.replacingOccurrences(of: code, with: character) }
        return text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
