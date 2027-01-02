import Foundation

/// A sound or subtitle track inside a video file.
public struct MediaTrack: Sendable, Hashable, Identifiable {
    public let id: Int
    public let language: Language?
    public let title: String?
    /// Such as "Dolby 5.1". Nothing for subtitles.
    public let sound: String?
    /// Only the lines in another language, such as signs.
    public let isForced: Bool
    public let isHearingImpaired: Bool
    public let isCommentary: Bool

    public init(
        id: Int, language: Language?, title: String? = nil, sound: String? = nil, isForced: Bool = false,
        isHearingImpaired: Bool = false, isCommentary: Bool = false
    ) {
        self.id = id
        self.language = language
        self.title = title
        self.sound = sound
        self.isForced = isForced
        self.isHearingImpaired = isHearingImpaired
        self.isCommentary = isCommentary
    }

    /// What a menu shows, such as "English · Dolby 5.1" or "Dutch · Forced".
    public var label: String {
        let title = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        // "English (Forced)" says it all.
        let titleSaysIt = language.map { title.range(of: $0.name, options: .caseInsensitive) != nil } ?? !title.isEmpty
        var parts = [titleSaysIt ? title : language?.name ?? "Unknown"]
        func add(_ part: String) {
            let isSaid = parts.contains { $0.range(of: part, options: .caseInsensitive) != nil }
            if !part.isEmpty, !isSaid { parts.append(part) }
        }
        // A title is often just the language again.
        if Language(title) != language || title.count > 3 { add(title) }
        add(sound ?? "")
        if isForced { add("Forced") }
        if isHearingImpaired { add("SDH") }
        if isCommentary { add("Commentary") }
        return parts.joined(separator: " · ")
    }
}

/// What the user picked for a film or series. Nothing means: never picked, so the file decides.
public struct TrackChoice: Sendable, Equatable, Codable {
    public struct Subtitles: Sendable, Equatable, Codable {
        /// Nothing means off.
        public let language: Language?
        public let isForced: Bool
        public let isHearingImpaired: Bool

        public static let off = Self(language: nil)

        public init(language: Language?, isForced: Bool = false, isHearingImpaired: Bool = false) {
            self.language = language
            self.isForced = isForced
            self.isHearingImpaired = isHearingImpaired
        }
    }

    public var audio: Language?
    public var subtitles: Subtitles?

    public init(audio: Language? = nil, subtitles: Subtitles? = nil) {
        self.audio = audio
        self.subtitles = subtitles
    }

    /// The subtitles in this file that fit best. Forced ones only show a few lines, so they never stand in for full ones.
    public func subtitles(in tracks: [MediaTrack]) -> MediaTrack? {
        guard let subtitles, let language = subtitles.language else { return nil }
        let fitting = tracks.filter { $0.language == language && $0.isForced == subtitles.isForced }
        return fitting.first { $0.isHearingImpaired == subtitles.isHearingImpaired && !$0.isCommentary }
            ?? fitting.first { !$0.isCommentary }
    }
}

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
