import BijouCore
import Foundation
import Observation

/// Searches every add-on while the user types.
@MainActor @Observable
final class SearchStore {
    enum Phase: Equatable {
        case idle, searching, found, failed
        /// With the text that was searched, because the user can be typing again.
        case nothing(String)
    }

    private(set) var phase = Phase.idle
    /// Stays until the next answer, so the screen does not flicker with every letter.
    private(set) var results = SearchResults()
    private var finished: (query: String, addons: [AddonAddress])?
    private var manifests: [AddonAddress: Manifest] = [:]

    /// Every new letter cancels this and starts a new one. So a cancelled search changes nothing anymore.
    func search(_ text: String, in addons: [AddonAddress]) async {
        guard let query = TitleSearch.query(text) else {
            phase = .idle
            finished = nil
            results = SearchResults()
            return
        }
        // Coming back to this tab is not a reason to search again.
        if let finished, finished == (query, addons) { return }
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        phase = .searching
        finished = nil

        // Every add-on by itself, so one that does not answer never holds up the others.
        var answers = [[Title]](repeating: [], count: addons.count)
        var hasAnswer = false
        var hasFailure = false
        await withTaskGroup(of: (Int, Manifest?, Answer).self) { group in
            for (index, address) in addons.enumerated() {
                group.addTask { [known = manifests[address]] in
                    guard let manifest = await Self.manifest(known, address) else { return (index, nil, .failed) }
                    return (index, manifest, await Self.ask(TitleSearch.all(of: manifest, at: address, for: query)))
                }
            }
            for await (index, manifest, answer) in group {
                guard !Task.isCancelled else { return }
                if let manifest { manifests[addons[index]] = manifest }
                switch answer {
                case .cannotSearch: continue
                case .failed: hasFailure = true
                case .titles(let titles):
                    hasAnswer = true
                    answers[index] = titles
                    results = SearchResults(answers)
                }
            }
        }
        guard !Task.isCancelled else { return }
        results = SearchResults(answers)
        phase = !results.isEmpty ? .found : hasFailure && !hasAnswer ? .failed : .nothing(query)
        if phase != .failed { finished = (query, addons) }
    }

    private enum Answer: Sendable {
        case cannotSearch, failed
        case titles([Title])
    }

    nonisolated private static func manifest(_ known: Manifest?, _ address: AddonAddress) async -> Manifest? {
        if let known { return known }
        return try? await Fetch.manifest(address)
    }

    /// Films and series at the same time.
    nonisolated private static func ask(_ searches: [TitleSearch]) async -> Answer {
        guard !searches.isEmpty else { return .cannotSearch }
        return await withTaskGroup(of: (Int, [Title]?).self) { group in
            for (index, search) in searches.enumerated() {
                group.addTask { (index, try? await Fetch.titles(search.url)) }
            }
            var found: [Int: [Title]] = [:]
            for await (index, titles) in group { found[index] = titles }
            return found.isEmpty ? .failed : .titles(found.sorted { $0.key < $1.key }.flatMap(\.value))
        }
    }
}
