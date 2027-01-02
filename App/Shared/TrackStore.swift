import BijouCore
import Foundation
import Observation

/// Remembers the sound and subtitles picked for each film and series, on this Apple TV.
@MainActor @Observable
final class TrackStore {
    private static let key = "tracks"
    private var memory: TrackMemory

    init() {
        let saved = UserDefaults.standard.data(forKey: Self.key)
        memory = saved.flatMap { try? TrackMemory(json: $0) } ?? TrackMemory()
    }

    func choice(for title: Title.ID) -> TrackChoice {
        #if DEBUG
            // `-captions en` at launch turns subtitles on, for the simulator check.
            if let language = Language(UserDefaults.standard.string(forKey: "captions")) {
                return TrackChoice(subtitles: .init(language: language))
            }
        #endif
        return memory.choice(for: title)
    }

    func remember(_ choice: TrackChoice, for title: Title.ID) {
        guard choice != self.choice(for: title) else { return }
        memory.remember(choice, for: title)
        if let json = try? memory.json() { UserDefaults.standard.set(json, forKey: Self.key) }
    }
}
