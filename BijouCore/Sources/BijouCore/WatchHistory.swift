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

    /// Opening something by accident leaves no trace.
    static let start: Double = 60
    /// The rest is credits.
    static let end = 0.95
    static let limit = 200

    /// The newest first.
    public private(set) var entries: [Entry] = []

    public init() {}

    /// Reads what `json` wrote. An entry that cannot be read is left out.
    public init(json: Data) throws {
        entries = try JSONDecoder().decode(LenientList<Entry>.self, from: json).items
            .filter { $0.duration > 0 && $0.duration.isFinite && $0.position.isFinite }
            .sorted { $0.watched > $1.watched }
    }

    public func json() throws -> Data { try JSONEncoder().encode(entries) }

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
        guard position / duration < Self.end else { return }
        entries.insert(Entry(playable: playable, position: position, duration: duration, watched: now), at: 0)
        entries.removeLast(max(entries.count - Self.limit, 0))
    }

    /// Forgets a film, or every episode of a series.
    public mutating func remove(_ title: Title.ID) { entries.removeAll { $0.playable.title.id == title } }
}
