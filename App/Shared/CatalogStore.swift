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
    private static let cinemeta = URL(string: "https://v3-cinemeta.strem.io/manifest.json")

    init(_ place: CatalogRow.Place) { self.place = place }

    /// Leaving the screen cancels this, and coming back starts a new one. So a cancelled load changes nothing anymore.
    func load() async {
        guard phase != .ready, let address = Self.cinemeta else { return }
        phase = .loading
        rows = []
        do {
            let manifest = try await Self.manifest(at: address)
            guard !Task.isCancelled else { return }
            let wanted = CatalogRow.rows(of: manifest, at: address, for: place)
            rows = wanted.map { Row(id: $0.id, title: $0.title) }
            // All at once, each shown when it arrives. A broken row disappears.
            await withTaskGroup(of: (URL, [Title]).self) { group in
                for row in wanted {
                    group.addTask { (row.id, (try? await Self.titles(at: row.url)) ?? []) }
                }
                for await (id, titles) in group {
                    guard !Task.isCancelled else { return }
                    guard let index = rows.firstIndex(where: { $0.id == id }) else { continue }
                    if titles.isEmpty { rows.remove(at: index) } else { rows[index].titles = titles }
                }
            }
        } catch {
            guard !Task.isCancelled else { return }
            rows = []
        }
        guard !Task.isCancelled else { return }
        phase = rows.isEmpty ? .failed : .ready
    }

    private nonisolated static func manifest(at url: URL) async throws -> Manifest {
        try Manifest(json: await fetch(url))
    }

    private nonisolated static func titles(at url: URL) async throws -> [Title] {
        try Title.list(json: await fetch(url))
    }

    private nonisolated static func fetch(_ url: URL) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 10))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
}
