import BijouCore
import Foundation
import Observation

/// Asks every add-on for streams of one film or episode.
@MainActor @Observable
final class StreamStore {
    enum Answer {
        case waiting, failed
        case list(StreamList)
    }

    struct Section: Identifiable {
        let id: AddonAddress
        let name: String
        var answer: Answer
    }

    /// Nothing until it is known which add-ons have streams.
    private(set) var sections: [Section]?

    /// Loads once. Coming back from the player shows the same list.
    func load(_ playable: Playable, from addons: [Addon], again: Bool) async {
        guard again || sections == nil else { return }
        sections = nil
        var manifests: [AddonAddress: Manifest] = [:]
        await withTaskGroup(of: (AddonAddress, Manifest?).self) { group in
            for addon in addons {
                group.addTask { (addon.address, try? await Fetch.manifest(addon.address)) }
            }
            for await (address, manifest) in group { manifests[address] = manifest }
        }
        guard !Task.isCancelled else { return }

        let found = addons.compactMap { addon -> Section? in
            guard let manifest = manifests[addon.address] else {
                return Section(id: addon.address, name: addon.name, answer: .failed)
            }
            guard manifest.offers("stream", type: playable.kind.rawValue, id: playable.id) else { return nil }
            return Section(id: addon.address, name: addon.name, answer: .waiting)
        }
        sections = found
        await withTaskGroup(of: (AddonAddress, StreamList?).self) { group in
            for section in found {
                guard case .waiting = section.answer else { continue }
                group.addTask { (section.id, try? await Fetch.streams(playable, from: section.id)) }
            }
            for await (address, list) in group {
                guard !Task.isCancelled else { break }
                guard let index = sections?.firstIndex(where: { $0.id == address }) else { continue }
                sections?[index].answer = list.map { .list($0) } ?? .failed
            }
        }
        // Half a list is not worth keeping.
        if Task.isCancelled { sections = nil }
    }
}
