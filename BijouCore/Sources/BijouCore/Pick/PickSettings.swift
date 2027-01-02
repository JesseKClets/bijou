import Foundation

/// What the user told Bijou about their TV and sound.
public struct PickSettings: Sendable, Equatable, Codable {
    public enum Quality: String, Sendable, Codable, CaseIterable { case p2160, p1080 }
    public enum Speakers: String, Sendable, Codable, CaseIterable {
        case tv, two, surround, atmos
        /// Whether the sound goes to a soundbar or receiver.
        public var isReceiver: Bool { self != .tv }
    }
    public enum FileSize: String, Sendable, Codable, CaseIterable { case automatic, smaller, best }

    public var quality = Quality.p2160
    public var speakers = Speakers.tv
    public var language = Language.english
    public var fileSize = FileSize.automatic

    public init() {}

    /// Something unreadable becomes the default, and the rest stays.
    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        quality = fields.lenient(Quality.self, .quality) ?? quality
        speakers = fields.lenient(Speakers.self, .speakers) ?? speakers
        language = fields.lenient(Language.self, .language) ?? language
        fileSize = fields.lenient(FileSize.self, .fileSize) ?? fileSize
    }
}

extension Language {
    public static let english = Language(known: "en")

    /// To choose from.
    public static let common = [
        "en", "nl", "fr", "de", "es", "it", "pt", "pl", "ru", "uk", "cs", "sk", "hu", "ro", "el", "tr", "ar", "he",
        "fa",
        "hi", "ta", "te", "ja", "ko", "zh", "th", "vi", "id", "da", "sv", "no", "fi",
    ].compactMap { Language($0) }
}
