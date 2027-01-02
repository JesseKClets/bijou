import Foundation

/// A subtitle file outside the video. The link can hold a key, so never show or log it.
public struct SubtitleSource: Sendable, Hashable, Identifiable {
    public let url: URL
    public let language: Language
    /// What the menu shows.
    public let name: String
    public var id: URL { url }

    public init(url: URL, language: Language, name: String) {
        self.url = url
        self.language = language
        self.name = name
    }
}

/// The files of one language, the best first.
public struct SubtitleSources: Sendable, Equatable, Identifiable {
    public let language: Language
    public let files: [SubtitleSource]
    public var id: Language { language }

    public init(language: Language, files: [SubtitleSource]) {
        self.language = language
        self.files = files
    }
}

/// The sound and subtitles of a video, and which are on.
public struct Tracks: Sendable, Equatable {
    public enum Subtitle: Sendable, Hashable {
        case off
        case track(MediaTrack.ID)
        case file(SubtitleSource)
    }

    public var sounds: [MediaTrack] = []
    public var sound: MediaTrack.ID?
    /// In the video itself.
    public var subtitles: [MediaTrack] = []
    public var files: [SubtitleSources] = []
    public var subtitle = Subtitle.off

    public init() {}

    public var hasSubtitles: Bool { !subtitles.isEmpty || !files.isEmpty }

    /// The subtitles that fit what the user picked before: in the video first, then a file.
    public func remembered(_ choice: TrackChoice) -> Subtitle? {
        guard let wanted = choice.subtitles, wanted.language != nil else { return nil }
        if let track = choice.subtitles(in: subtitles) { return .track(track.id) }
        // A file is never only the forced lines.
        guard !wanted.isForced else { return nil }
        return files.first { $0.language == wanted.language }?.files.first.map(Subtitle.file)
    }

    /// What to remember after the user picked this. Nothing if the track does not say its language.
    public func choice(for subtitle: Subtitle) -> TrackChoice.Subtitles? {
        switch subtitle {
        case .off: return .off
        case .file(let file): return .init(language: file.language)
        case .track(let id):
            guard let track = subtitles.first(where: { $0.id == id }), let language = track.language else { return nil }
            return .init(language: language, isForced: track.isForced, isHearingImpaired: track.isHearingImpaired)
        }
    }
}
