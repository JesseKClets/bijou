import Foundation

/// Something an add-on found that can be played directly.
/// The link and the headers can hold a key, so never show or log them.
public struct MediaStream: Sendable, Hashable, Identifiable {
    /// The place in the add-on's list.
    public let id: Int
    public let name: String
    /// What the add-on says about it, such as the file name and the size.
    public let details: String?
    public let url: URL
    public let headers: [String: String]
    /// The file's name, if the add-on says so.
    public let filename: String?
    /// In bytes, if the add-on says so.
    public var size: Double?
    /// The add-on gives streams of the same release the same one, so the next episode can use it.
    public var family: String?

    public init(
        id: Int, name: String, details: String?, url: URL, headers: [String: String], filename: String?,
        size: Double? = nil, family: String? = nil
    ) {
        self.id = id
        self.name = name
        self.details = details
        self.url = url
        self.headers = headers
        self.filename = filename
        self.size = size
        self.family = family
    }

    /// Everything that says which version of the video this is, to find subtitles that fit.
    public var version: String { [filename, name, details].compactMap { $0 }.joined(separator: " ") }
}

/// An add-on's answer, in the add-on's own order.
public struct StreamList: Sendable, Equatable {
    public let streams: [MediaStream]
    /// How many were torrents without a direct link. Bijou cannot play those.
    public let torrents: Int

    public init(json: Data) throws {
        struct Page: Decodable { let streams: LenientList<Entry> }
        let entries = try JSONDecoder().decode(Page.self, from: json).streams.items
        streams = entries.enumerated().compactMap { index, entry in
            guard let url = entry.url else { return nil }
            return MediaStream(
                id: index, name: entry.name, details: entry.details, url: url, headers: entry.headers,
                filename: entry.filename, size: entry.size, family: entry.family)
        }
        torrents = entries.count { $0.url == nil && $0.isTorrent }
    }
}

private struct Entry: Decodable {
    let name: String
    let details: String?
    let url: URL?
    let isTorrent: Bool
    let headers: [String: String]
    let filename: String?
    let size: Double?
    let family: String?

    private enum Key: String, CodingKey { case name, title, description, url, infoHash, behaviorHints }
    private struct Hints: Decodable {
        struct Proxy: Decodable { let request: [String: String]? }
        let proxyHeaders: Proxy?
        let filename: String?
        let size: Double?
        let family: String?

        private enum Key: String, CodingKey { case proxyHeaders, filename, videoSize, bingeGroup }

        init(from decoder: any Decoder) throws {
            let fields = try decoder.container(keyedBy: Key.self)
            proxyHeaders = fields.lenient(Proxy.self, .proxyHeaders)
            func text(_ key: Key) -> String? {
                fields.lenient(String.self, key).flatMap { $0.allSatisfy(\.isWhitespace) ? nil : $0 }
            }
            filename = text(.filename)
            size = fields.lenient(Double.self, .videoSize).flatMap { (1...1e15).contains($0) ? $0 : nil }
            family = text(.bingeGroup)
        }
    }

    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: Key.self)
        func text(_ key: Key) -> String? {
            let value = fields.lenient(String.self, key)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return value.flatMap { $0.isEmpty ? nil : $0 }
        }
        // The name is often two short lines: the add-on and the quality.
        name =
            text(.name)?.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }.joined(separator: " · ") ?? "Stream"
        details = text(.description) ?? text(.title)
        url = text(.url).flatMap(URL.init(web:))
        isTorrent = text(.infoHash) != nil
        let hints = fields.lenient(Hints.self, .behaviorHints)
        headers = hints?.proxyHeaders?.request ?? [:]
        filename = hints?.filename
        size = hints?.size
        family = hints?.family
    }
}
