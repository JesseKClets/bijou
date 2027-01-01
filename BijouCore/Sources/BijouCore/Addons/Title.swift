import Foundation

/// A film or series as it appears in a row.
public struct Title: Sendable, Hashable, Identifiable {
    public let id: String
    public let kind: TitleKind
    public let name: String
    public let poster: URL?

    public init(id: String, kind: TitleKind, name: String, poster: URL? = nil) {
        self.id = id
        self.kind = kind
        self.name = name
        self.poster = poster
    }

    /// The usable titles of a catalog response, each once.
    public static func list(json: Data) throws -> [Title] {
        struct Page: Decodable { let metas: LenientList<Title> }
        var seen = Set<String>()
        return try JSONDecoder().decode(Page.self, from: json).metas.items.filter { seen.insert($0.id).inserted }
    }
}

extension Title: Codable {
    private enum Key: String, CodingKey { case id, type, name, poster }
    private struct UnknownKind: Error {}

    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: Key.self)
        id = try fields.decode(String.self, forKey: .id)
        name = try fields.decode(String.self, forKey: .name)
        guard let kind = TitleKind(rawValue: try fields.decode(String.self, forKey: .type)) else { throw UnknownKind() }
        self.kind = kind
        poster = fields.lenient(String.self, .poster).flatMap(Self.posterURL)
    }

    public func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: Key.self)
        try fields.encode(id, forKey: .id)
        try fields.encode(kind, forKey: .type)
        try fields.encode(name, forKey: .name)
        try fields.encodeIfPresent(poster?.absoluteString, forKey: .poster)
    }

    /// Cinemeta lists posters of 300x400, which look soft on a TV. The same address has a large one.
    static func posterURL(_ text: String) -> URL? {
        let large = text.replacingOccurrences(
            of: "://images.metahub.space/poster/small/", with: "://images.metahub.space/poster/large/")
        return URL(web: large)
    }
}
