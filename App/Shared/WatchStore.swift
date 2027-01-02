import BijouCore
import Foundation
import Observation

/// Remembers where the user stopped, on this Apple TV. tvOS only keeps small settings for certain, so it lives there.
@MainActor @Observable
final class WatchStore {
    private static let key = "history"
    private(set) var history: WatchHistory

    init() {
        let saved = UserDefaults.standard.data(forKey: Self.key)
        history = saved.flatMap { try? WatchHistory(json: $0) } ?? WatchHistory()
        #if DEBUG
            // `-watched tt0099785` at launch puts a film in Continue Watching, for screenshots.
            if let id = UserDefaults.standard.string(forKey: "watched") {
                let poster = URL(string: "https://images.metahub.space/poster/large/\(id)/img")
                history.record(
                    Playable(film: Title(id: id, kind: .film, name: "Home Alone", poster: poster)),
                    position: 2400, duration: 6180, now: .now)
            }
            // `-episodes tt0944947` finishes the first episode of its second season and starts the next one.
            if let id = UserDefaults.standard.string(forKey: "episodes") {
                let json = #"""
                    {"meta":{"id":"\#(id)","type":"series","name":"Series","videos":[
                    {"id":"\#(id):2:1","season":2,"episode":1},{"id":"\#(id):2:2","season":2,"episode":2}]}}
                    """#
                if let series = try? TitleDetails(json: Data(json.utf8)), let season = series.seasons.first {
                    for (episode, position) in zip(season.episodes, [3290.0, 1200]) {
                        history.record(
                            Playable(episode, of: series.title), position: position, duration: 3300,
                            now: .now + position / -1000)
                    }
                }
            }
        #endif
    }

    func record(_ playable: Playable, position: Double, duration: Double) {
        change { $0.record(playable, position: position, duration: duration, now: .now) }
    }

    func remove(_ title: Title.ID) { change { $0.remove(title) } }

    private func change(_ edit: (inout WatchHistory) -> Void) {
        var changed = history
        edit(&changed)
        guard changed != history, let json = try? changed.json() else { return }
        history = changed
        UserDefaults.standard.set(json, forKey: Self.key)
    }
}
