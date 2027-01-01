import Foundation

/// One row of posters, and the address to get it from.
public struct CatalogRow: Sendable, Equatable, Identifiable {
    public enum Place: Sendable { case home, films, series }

    public let title: String
    public let url: URL
    public var id: URL { url }

    /// Few rows on purpose.
    private static let homeLimit = 4

    /// The rows for a screen, in the order of the add-on.
    /// - Parameter manifest: The address of the add-on's `manifest.json`.
    public static func rows(of addon: Manifest, at manifest: URL, for place: Place) -> [CatalogRow] {
        let base = manifest.deletingLastPathComponent().absoluteString
        let rows = addon.catalogs.compactMap { catalog -> CatalogRow? in
            guard let kind = TitleKind(rawValue: catalog.type), place.shows(kind),
                let extra = catalog.requiredExtra,
                let url = URL(string: base + "catalog/\(escape(catalog.type))/\(escape(catalog.id))\(extra).json")
            else { return nil }
            let name = catalog.name ?? addon.name
            guard place == .home else { return CatalogRow(title: name, url: url) }
            return CatalogRow(title: "\(name) \(kind == .film ? "Films" : "Series")", url: url)
        }
        return place == .home ? Array(rows.prefix(homeLimit)) : rows
    }

    fileprivate static func escape(_ text: String) -> String {
        let plain = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        return text.addingPercentEncoding(withAllowedCharacters: plain) ?? ""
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
    /// The path part for what this catalog insists on, using its first option.
    /// Nothing if it needs something only the user can give, such as a search.
    fileprivate var requiredExtra: String? {
        var parts: [String] = []
        for extra in extras where extra.isRequired {
            guard let first = extra.options.first else { return nil }
            parts.append("\(CatalogRow.escape(extra.name))=\(CatalogRow.escape(first))")
        }
        return parts.isEmpty ? "" : "/" + parts.joined(separator: "&")
    }
}
