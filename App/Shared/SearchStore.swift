import BijouCore
import Foundation
import Observation

/// Searches every add-on while the user types.
@MainActor @Observable
final class SearchStore {
    enum Phase: Equatable { case idle, searching, found, nothing, failed }

    private(set) var phase = Phase.idle
    /// Stays until the next answer, so the screen does not flicker with every letter.
    private(set) var results = SearchResults()
    private var manifests: [AddonAddress: Manifest] = [:]

    /// Every new letter cancels this and starts a new one. So a cancelled search changes nothing anymore.
    func search(_ text: String, in addons: [AddonAddress]) async {
        guard let query = TitleSearch.query(text) else {
            phase = .idle
            results = SearchResults()
            return
        }
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        phase = .searching

        await withTaskGroup(of: (AddonAddress, Manifest?).self) { group in
            for address in addons where manifests[address] == nil {
                group.addTask { (address, try? await Fetch.manifest(address)) }
            }
            for await (address, manifest) in group { manifests[address] = manifest }
        }
        guard !Task.isCancelled else { return }

        let searches = addons.flatMap { address in
            manifests[address].map { TitleSearch.all(of: $0, at: address, for: query) } ?? []
        }
        var answers = [[Title]](repeating: [], count: searches.count)
        var failures = 0
        await withTaskGroup(of: (Int, [Title]?).self) { group in
            for (index, search) in searches.enumerated() {
                group.addTask { (index, try? await Fetch.titles(search.url)) }
            }
            for await (index, titles) in group {
                guard !Task.isCancelled else { return }
                if let titles { answers[index] = titles } else { failures += 1 }
                let found = SearchResults(answers)
                if !found.isEmpty { results = found }
            }
        }
        guard !Task.isCancelled else { return }
        results = SearchResults(answers)
        phase = !results.isEmpty ? .found : failures == searches.count ? .failed : .nothing
    }
}
