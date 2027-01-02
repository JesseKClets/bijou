import BijouCore
import Foundation
import Observation

/// What the user wants to watch on, and which versions played before. Kept on this Apple TV.
@MainActor @Observable
final class PickStore {
    private static let setup = "setupDone"
    private static let key = "picture"
    private static let played = "releases"

    private(set) var isSetUp = UserDefaults.standard.bool(forKey: setup)
    var settings: PickSettings {
        didSet {
            if let json = try? JSONEncoder().encode(settings) { UserDefaults.standard.set(json, forKey: Self.key) }
        }
    }
    private var memory: ReleaseMemory

    init() {
        let saved = UserDefaults.standard.data(forKey: Self.key)
        settings = saved.flatMap { try? JSONDecoder().decode(PickSettings.self, from: $0) } ?? PickSettings()
        memory = UserDefaults.standard.data(forKey: Self.played).flatMap { try? ReleaseMemory(json: $0) } ?? .init()
    }

    func finishSetup() {
        isSetUp = true
        UserDefaults.standard.set(true, forKey: Self.setup)
    }

    func picker(for playable: Playable) -> Picker {
        Picker(
            settings: settings, title: playable.title.name, episode: playable.episodeName, length: playable.length,
            before: memory.before(playable))
    }

    func language(for playable: Playable) -> Language? { memory.language(playable) }

    func remember(_ stream: MediaStream, for playable: Playable, in language: Language?) {
        memory.remember(stream, for: playable, in: language)
        if let json = try? memory.json() { UserDefaults.standard.set(json, forKey: Self.played) }
    }
}
