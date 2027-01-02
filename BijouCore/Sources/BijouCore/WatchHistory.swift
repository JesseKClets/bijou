import Foundation

/// Where the user stopped in each film and episode. It never holds links, because those can contain keys.
public struct WatchHistory: Sendable, Equatable {
    public struct Entry: Sendable, Hashable, Codable, Identifiable {
        public let playable: Playable
        /// In seconds.
        public let position: Double
        public let duration: Double
        public let watched: Date
        public var id: String { playable.id }
        /// From 0 to 1.
        public var progress: Double { min(max(position / duration, 0), 1) }
    }

    /// Something the user watched to the end.
    struct Finished: Sendable, Equatable, Codable {
        let id: String
        let title: Title.ID
        let watched: Date
    }

    /// Opening something by accident leaves no trace.
    static let start: Double = 60
    /// The rest is credits.
    static let end = 0.95
    /// Time to offer the next episode.
    public static func isAtEnd(_ position: Double, of duration: Double) -> Bool {
        duration.isFinite && duration > 0 && position.isFinite && position / duration >= end
    }

    static let limit = 200
    /// More, because a check mark is small and a long series has many.
    static let finishedLimit = 2000

    /// The newest first.
    public private(set) var entries: [Entry] = []
    /// The newest first.
    private(set) var finished: [Finished] = []

    public init() {}

    /// Reads what `json` wrote. An entry that cannot be read is left out.
    public init(json: Data) throws {
        struct Saved: Decodable {
            let entries: LenientList<Entry>
            let finished: LenientList<Finished>?
        }
        let all: LenientList<Entry>
        if let saved = try? JSONDecoder().decode(Saved.self, from: json) {
            all = saved.entries
            finished = (saved.finished?.items ?? []).sorted { $0.watched > $1.watched }
        } else {
            // Until v0.0.13 it was only the list.
            all = try JSONDecoder().decode(LenientList<Entry>.self, from: json)
        }
        entries = all.items
            .filter { $0.duration > 0 && $0.duration.isFinite && $0.position.isFinite }
            .sorted { $0.watched > $1.watched }
    }

    public func json() throws -> Data {
        struct Saved: Encodable {
            let entries: [Entry]
            let finished: [Finished]
        }
        return try JSONEncoder().encode(Saved(entries: entries, finished: finished))
    }

    /// Whether the user watched it to the end, and is not watching it again.
    public func isFinished(_ id: Playable.ID) -> Bool {
        finished.contains { $0.id == id } && !entries.contains { $0.id == id }
    }

    /// The episode to go on with: the last one, or the one after it if that is finished.
    /// The first one if nothing was watched, and the last one if there is nothing after it yet.
    public func current(in series: TitleDetails, now: Date) -> Episode? {
        let episodes = series.seasons.flatMap(\.episodes)
        let watched = entries.map { ($0.id, $0.watched) } + finished.map { ($0.id, $0.watched) }
        let last = watched.filter { item in episodes.contains { $0.id == item.0 } }.max { $0.1 < $1.1 }
        guard let last, let index = episodes.firstIndex(where: { $0.id == last.0 }) else { return episodes.first }
        guard isFinished(last.0) else { return episodes[index] }
        return series.episode(after: last.0, now: now) ?? episodes[index]
    }

    /// Where to start, or nothing for the beginning.
    public func position(of playable: Playable) -> Double? { entries.first { $0.id == playable.id }?.position }

    /// What the user has not finished, one per film or series: the last episode of each.
    public var unfinished: [Entry] {
        var seen = Set<Title.ID>()
        return entries.filter { seen.insert($0.playable.title.id).inserted }
    }

    public mutating func record(_ playable: Playable, position: Double, duration: Double, now: Date) {
        guard position.isFinite, duration.isFinite, duration > 0, position >= Self.start else { return }
        let old = entries.firstIndex { $0.id == playable.id }
        // Some add-ons play a short clip while the real video is not there yet. That says nothing about the film.
        if let old, duration < entries[old].duration / 2 { return }
        if let old { entries.remove(at: old) }
        guard position / duration < Self.end else {
            finished.removeAll { $0.id == playable.id }
            finished.insert(Finished(id: playable.id, title: playable.title.id, watched: now), at: 0)
            finished.removeLast(max(finished.count - Self.finishedLimit, 0))
            return
        }
        entries.insert(Entry(playable: playable, position: position, duration: duration, watched: now), at: 0)
        entries.removeLast(max(entries.count - Self.limit, 0))
    }

    /// Forgets a film, or every episode of a series.
    public mutating func remove(_ title: Title.ID) { entries.removeAll { $0.playable.title.id == title } }
}
