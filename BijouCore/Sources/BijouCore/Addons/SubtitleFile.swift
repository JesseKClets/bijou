import Foundation

/// A subtitle file that an add-on found. The link can hold a key, so never show or log it.
public struct SubtitleFile: Sendable, Hashable, Identifiable {
    public let url: URL
    public let language: Language
    /// The video it was made for, if the add-on says so.
    public let release: String?
    public var id: URL { url }

    /// The usable files of an add-on's answer, each once.
    public static func list(json: Data) throws -> [SubtitleFile] {
        struct Page: Decodable { let subtitles: LenientList<SubtitleFile> }
        var seen = Set<URL>()
        return try JSONDecoder().decode(Page.self, from: json).subtitles.items.filter { seen.insert($0.url).inserted }
    }
}

extension SubtitleFile: Decodable {
    private enum Key: String, CodingKey { case url, lang, subtitleFileName, movieReleaseName }
    private struct Unusable: Error {}

    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: Key.self)
        guard let url = URL(web: try fields.decode(String.self, forKey: .url)),
            let language = Language(fields.lenient(String.self, .lang))
        else { throw Unusable() }
        self.url = url
        self.language = language
        let names = [Key.subtitleFileName, .movieReleaseName].compactMap { fields.lenient(String.self, $0) }
        release = names.first { !$0.isEmpty }
    }
}

/// The files of one language, the best match first.
public struct SubtitleGroup: Sendable, Equatable, Identifiable {
    static let limit = 5
    public let language: Language
    public let files: [SubtitleFile]
    public var id: Language { language }

    /// Add-ons send hundreds of files. Keeps the few per language whose names look most like the video's:
    /// those were made for the same version, so their timing fits.
    public static func groups(_ files: [SubtitleFile], for video: String, preferring: [Language]) -> [SubtitleGroup] {
        let wanted = words(video)
        func match(_ file: SubtitleFile) -> Int { words(file.release ?? "").intersection(wanted).count }
        // Two add-ons can have the same file.
        var seen = Set<URL>()
        let files = files.filter { seen.insert($0.url).inserted }
        return Dictionary(grouping: files, by: \.language).map { language, files in
            let ranked = files.map { (file: $0, match: match($0)) }.enumerated()
                .sorted { ($1.element.match, $0.offset) < ($0.element.match, $1.offset) }
            return SubtitleGroup(language: language, files: ranked.prefix(limit).map(\.element.file))
        }.sorted {
            let places = [$0, $1].map { preferring.firstIndex(of: $0.language) ?? preferring.count }
            return (places[0], $0.language.name) < (places[1], $1.language.name)
        }
    }

    private static func words(_ text: String) -> Set<Substring> {
        Set(text.lowercased()[...].split { !$0.isLetter && !$0.isNumber })
    }
}
