import Foundation

/// A sound or subtitle track inside a video file.
public struct MediaTrack: Sendable, Hashable, Identifiable {
    public let id: Int
    public let language: Language?
    public let title: String?
    /// Such as "Dolby Digital 5.1". Nothing for subtitles.
    public let sound: String?
    /// Only the lines in another language, such as signs.
    public let isForced: Bool
    public let isHearingImpaired: Bool
    public let isCommentary: Bool
    /// The file starts with this one.
    public let isDefault: Bool

    public init(
        id: Int, language: Language?, title: String? = nil, sound: String? = nil, isForced: Bool = false,
        isHearingImpaired: Bool = false, isCommentary: Bool = false, isDefault: Bool = false
    ) {
        // The engine makes up "ENG (aac)" or "Track 3 (dca)" for a track without a title.
        let title = title.flatMap { $0.wholeMatch(of: #/(\w{2,3}|Track \d+) \([a-z0-9_]+\)/#) == nil ? $0 : nil }
        // Files often only say these in the title.
        let marks = Marks(title, language: language, isSound: sound != nil)
        self.id = id
        self.language = language
        self.title = title
        self.sound = sound
        self.isForced = isForced || marks.isForced
        self.isHearingImpaired = isHearingImpaired || marks.isHearingImpaired
        self.isCommentary = isCommentary || marks.isCommentary
        self.isDefault = isDefault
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
