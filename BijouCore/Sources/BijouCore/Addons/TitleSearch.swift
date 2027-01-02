import Foundation

/// What to ask an add-on to search for films or series.
public struct TitleSearch: Sendable, Equatable {
    public let kind: TitleKind
    /// Can contain a key, so never show it.
    public let url: URL

    /// One letter finds everything and nothing.
    static let minimum = 2

    /// The text to search for, or nothing if it is too short. Also tidies what dictation adds.
    public static func query(_ text: String) -> String? {
        let words = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return words.count >= minimum ? words : nil
    }

    /// Every catalog of this add-on that can be searched.
    public static func all(of addon: Manifest, at address: AddonAddress, for query: String) -> [TitleSearch] {
        addon.catalogs.compactMap { catalog in
            guard let kind = TitleKind(rawValue: catalog.type), catalog.extras.contains(where: { $0.name == "search" }),
                let others = catalog.requiredExtra(except: "search"),
                let url = address.request(
                    "catalog", type: catalog.type, id: catalog.id, extra: [("search", query)] + others)
            else { return nil }
            return TitleSearch(kind: kind, url: url)
        }
    }
}

/// What all add-ons found, each title once.
public struct SearchResults: Sendable, Equatable {
    public private(set) var films: [Title] = []
    public private(set) var series: [Title] = []
    public var isEmpty: Bool { films.isEmpty && series.isEmpty }

    static let limit = 40

    /// - Parameter answers: One per search, in the order of the add-ons.
    public init(_ answers: [[Title]] = []) {
        // Some add-ons number films and series separately, so a film can have the id of a series.
        var seen: [TitleKind: Set<Title.ID>] = [:]
        for title in answers.joined() where seen[title.kind, default: []].insert(title.id).inserted {
            switch title.kind {
            case .film: if films.count < Self.limit { films.append(title) }
            case .series: if series.count < Self.limit { series.append(title) }
            }
        }
    }
}
