import Foundation

/// One row of posters, and the address to get it from.
public struct CatalogRow: Sendable, Equatable, Identifiable {
    public enum Place: Sendable { case home, films, series }

    public let title: String
    /// Can contain a key, so never show it.
    public let url: URL
    public var id: URL { url }

    /// Few rows on purpose. Cinemeta fills Home, other add-ons get a little room below it.
    private static let homeLimit = 4
    private static let homeLimitForOthers = 2

    /// The rows for a screen, in the order of the add-on.
    /// - Parameter isMain: Whether this is the add-on that fills Home.
    public static func rows(
        of addon: Manifest, at address: AddonAddress, for place: Place, isMain: Bool = true
    ) -> [CatalogRow] {
        let rows = addon.catalogs.compactMap { catalog -> CatalogRow? in
            guard let kind = TitleKind(rawValue: catalog.type), place.shows(kind),
                let extra = catalog.requiredExtra(),
                let url = address.request("catalog", type: catalog.type, id: catalog.id, extra: extra)
            else { return nil }
            let name = catalog.name ?? addon.name
            guard place == .home else { return CatalogRow(title: name, url: url) }
            return CatalogRow(title: "\(name) \(kind == .film ? "Films" : "Series")", url: url)
        }
        return place == .home ? Array(rows.prefix(isMain ? homeLimit : homeLimitForOthers)) : rows
    }
}

extension CatalogRow.Place {
    fileprivate func shows(_ kind: TitleKind) -> Bool {
        switch self {
        case .home: true
        case .films: kind == .film
        case .series: kind == .series
        }
    }
}

extension Catalog {
    /// What this catalog insists on, using its first option. `known` is filled in by someone else.
    /// Nothing if it needs something only the user can give, such as a search.
    func requiredExtra(except known: String? = nil) -> [(name: String, value: String)]? {
        var found: [(name: String, value: String)] = []
        for extra in extras where extra.isRequired && extra.name != known {
            guard let first = extra.options.first else { return nil }
            found.append((extra.name, first))
        }
        return found
    }
}
