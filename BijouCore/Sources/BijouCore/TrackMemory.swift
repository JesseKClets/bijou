import Foundation

/// The user's choices per film and series. A series counts as one, so the next episode starts the same way.
public struct TrackMemory: Sendable, Equatable {
    struct Entry: Sendable, Equatable, Codable {
        let title: Title.ID
        let choice: TrackChoice
    }

    static let limit = 200
    /// The newest first.
    private(set) var entries: [Entry] = []

    public init() {}

    /// Reads what `json` wrote. An entry that cannot be read is left out.
    public init(json: Data) throws { entries = try JSONDecoder().decode(LenientList<Entry>.self, from: json).items }

    public func json() throws -> Data { try JSONEncoder().encode(entries) }

    public func choice(for title: Title.ID) -> TrackChoice {
        entries.first { $0.title == title }?.choice ?? TrackChoice()
    }

    public mutating func remember(_ choice: TrackChoice, for title: Title.ID) {
        entries.removeAll { $0.title == title }
        guard choice != TrackChoice() else { return }
        entries.insert(Entry(title: title, choice: choice), at: 0)
        entries.removeLast(max(entries.count - Self.limit, 0))
    }
}
