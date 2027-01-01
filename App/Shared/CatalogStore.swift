import BijouCore
import Foundation
import Observation

/// Loads the rows of one screen. What to load is up to BijouCore.
@MainActor @Observable
final class CatalogStore {
    enum Phase { case loading, ready, failed }

    struct Row: Identifiable {
        let id: URL
        let title: String
        /// Nothing while it loads.
        var titles: [Title]?
    }

    private(set) var phase = Phase.loading
    private(set) var rows: [Row] = []

    private let place: CatalogRow.Place
    private var loaded: [AddonAddress]?

    init(_ place: CatalogRow.Place) { self.place = place }

    /// Leaving the screen cancels this, and coming back starts a new one. So a cancelled load changes nothing anymore.
    func load(from addons: [AddonAddress]) async {
        guard !Task.isCancelled, phase != .ready || loaded != addons else { return }
        phase = .loading
        rows = []
        // In the order of the add-ons. One that does not answer is left out.
        var found = [[CatalogRow]](repeating: [], count: addons.count)
        await withTaskGroup(of: (Int, [CatalogRow]).self) { group in
            for (index, address) in addons.enumerated() {
                group.addTask { [place] in
                    guard let manifest = try? await Fetch.manifest(address) else { return (index, []) }
                    return (index, CatalogRow.rows(of: manifest, at: address, for: place, isMain: index == 0))
                }
            }
            for await (index, rows) in group { found[index] = rows }
        }
        guard !Task.isCancelled else { return }

        let wanted = found.flatMap { $0 }
        rows = wanted.map { Row(id: $0.id, title: $0.title) }
        // All at once, each shown when it arrives. A broken row disappears.
        await withTaskGroup(of: (URL, [Title]).self) { group in
            for row in wanted {
                group.addTask { (row.id, (try? await Fetch.titles(row.url)) ?? []) }
            }
            for await (id, titles) in group {
                guard !Task.isCancelled else { return }
                guard let index = rows.firstIndex(where: { $0.id == id }) else { continue }
                if titles.isEmpty { rows.remove(at: index) } else { rows[index].titles = titles }
            }
        }
        guard !Task.isCancelled else { return }
        phase = rows.isEmpty ? .failed : .ready
        loaded = addons
    }
}
