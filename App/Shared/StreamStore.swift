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
    /// Every add-on answered or gave up.
    var isDone: Bool {
        sections?.allSatisfy { if case .waiting = $0.answer { false } else { true } } ?? false
    }

    /// Everything found so far, per add-on.
    var lists: [[MediaStream]] {
        (sections ?? []).map { if case .list(let list) = $0.answer { list.streams } else { [] } }
    }

    /// The newest load. An older one that is still busy changes nothing anymore.
    private var current: UUID?

    func clear() {
        current = nil
        sections = nil
    }

    /// Loads once. Coming back from the player shows the same list.
    func load(_ playable: Playable, from addons: [Addon]) async {
        guard sections == nil else { return }
        let mine = UUID()
        current = mine
        var manifests: [AddonAddress: Manifest] = [:]
        await withTaskGroup(of: (AddonAddress, Manifest?).self) { group in
            for addon in addons {
                group.addTask { (addon.address, try? await Fetch.manifest(addon.address)) }
            }
            for await (address, manifest) in group { manifests[address] = manifest }
        }
        guard !Task.isCancelled, current == mine else { return }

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
                guard !Task.isCancelled, current == mine else { break }
                guard let index = sections?.firstIndex(where: { $0.id == address }) else { continue }
                sections?[index].answer = list.map { .list($0) } ?? .failed
            }
        }
        // Half a list is not worth keeping.
        if Task.isCancelled, current == mine { sections = nil }
    }
}
