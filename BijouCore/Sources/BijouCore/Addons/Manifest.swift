import Foundation

public enum TitleKind: String, Sendable, Hashable {
    case film = "movie"
    case series
}

/// What an add-on says it offers. Only the parts Bijou uses.
public struct Manifest: Sendable, Equatable {
    public let name: String
    public let catalogs: [Catalog]

    public init(json: Data) throws {
        self = try JSONDecoder().decode(Manifest.self, from: json)
    }
}

public struct Catalog: Sendable, Equatable {
    public struct Extra: Sendable, Equatable {
        public let name: String
        public let isRequired: Bool
        public let options: [String]
    }

    public let type: String
    public let id: String
    public let name: String?
    public let extras: [Extra]
}

extension Manifest: Decodable {
    private enum Key: String, CodingKey { case name, catalogs }

    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: Key.self)
        name = fields.lenient(String.self, .name) ?? "Add-on"
        catalogs = fields.lenient(LenientList<Catalog>.self, .catalogs)?.items ?? []
    }
}

extension Catalog: Decodable {
    private enum Key: String, CodingKey { case type, id, name, extra }

    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: Key.self)
        type = try fields.decode(String.self, forKey: .type)
        id = try fields.decode(String.self, forKey: .id)
        name = fields.lenient(String.self, .name)
        extras = fields.lenient(LenientList<Extra>.self, .extra)?.items ?? []
    }
}

extension Catalog.Extra: Decodable {
    private enum Key: String, CodingKey { case name, isRequired, options }

    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: Key.self)
        name = try fields.decode(String.self, forKey: .name)
        isRequired = fields.lenient(Bool.self, .isRequired) ?? false
        options = fields.lenient(LenientList<LenientText>.self, .options)?.items.map(\.value) ?? []
    }
}
