import Foundation

public enum TitleKind: String, Sendable, Hashable, Decodable {
    case film = "movie"
    case series
}

/// What an add-on says it offers. Only the parts Bijou uses.
public struct Manifest: Sendable, Equatable {
    /// Something an add-on can be asked for, and for which titles.
    public struct Resource: Sendable, Equatable {
        public let name: String
        /// Nothing means: what the manifest says for the whole add-on.
        public let types: [String]?
        public let idPrefixes: [String]?
    }

    public let name: String
    public let description: String?
    public let logo: URL?
    public let catalogs: [Catalog]
    public let resources: [Resource]
    public let types: [String]
    public let idPrefixes: [String]?
    /// The add-on does nothing until the user has set it up on its website.
    public let needsSetup: Bool

    public init(json: Data) throws {
        self = try JSONDecoder().decode(Manifest.self, from: json)
    }

    /// Whether it makes sense to ask this add-on, for example for the `stream` of an episode.
    public func offers(_ resource: String, type: String, id: String) -> Bool {
        resources.contains { entry in
            guard entry.name == resource, (entry.types ?? types).contains(type) else { return false }
            guard let prefixes = entry.idPrefixes ?? idPrefixes, !prefixes.isEmpty else { return true }
            return prefixes.contains { id.hasPrefix($0) }
        }
    }

    /// What it offers, in a few words.
    public var summary: String {
        let words = [("stream", "Streams"), ("catalog", "Titles"), ("meta", "Details"), ("subtitles", "Subtitles")]
        return words.filter { word in
            word.0 == "catalog" ? !catalogs.isEmpty : resources.contains { $0.name == word.0 }
        }.map(\.1).joined(separator: ", ")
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
    private enum Key: String, CodingKey {
        case id, name, description, logo, catalogs, resources, types, idPrefixes, behaviorHints
    }
    private struct Hints: Decodable { let configurationRequired: Bool? }
    private struct NotAManifest: Error {}

    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: Key.self)
        // Any website can answer with JSON, so insist on something only a manifest has.
        guard fields.contains(.resources) || fields.contains(.catalogs) else { throw NotAManifest() }
        let givenName = fields.lenient(String.self, .name)?.trimmingCharacters(in: .whitespacesAndNewlines)
        name = givenName.flatMap { $0.isEmpty ? nil : $0 } ?? "Add-on"
        description = fields.lenient(String.self, .description)
        logo = fields.lenient(String.self, .logo).flatMap { URL(string: $0) }
        catalogs = fields.lenient(LenientList<Catalog>.self, .catalogs)?.items ?? []
        resources = fields.lenient(LenientList<Resource>.self, .resources)?.items ?? []
        types = fields.lenient(LenientList<String>.self, .types)?.items ?? []
        idPrefixes = fields.lenient(LenientList<String>.self, .idPrefixes)?.items
        needsSetup = fields.lenient(Hints.self, .behaviorHints)?.configurationRequired ?? false
    }
}

extension Manifest.Resource: Decodable {
    private enum Key: String, CodingKey { case name, types, idPrefixes }

    /// Either just a name, or a name with its own rules.
    public init(from decoder: any Decoder) throws {
        if let name = try? decoder.singleValueContainer().decode(String.self) {
            self.init(name: name, types: nil, idPrefixes: nil)
            return
        }
        let fields = try decoder.container(keyedBy: Key.self)
        self.init(
            name: try fields.decode(String.self, forKey: .name),
            types: fields.lenient(LenientList<String>.self, .types)?.items,
            idPrefixes: fields.lenient(LenientList<String>.self, .idPrefixes)?.items)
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
