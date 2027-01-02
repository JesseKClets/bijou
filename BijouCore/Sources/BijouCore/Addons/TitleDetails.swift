import Foundation

/// Everything the title page shows.
public struct TitleDetails: Sendable, Equatable {
    public let id: String
    public let kind: TitleKind
    public let name: String
    /// Short facts for one line, such as the year and the length.
    public let facts: [String]
    public let description: String?
    public let background: URL?
    public let poster: URL?
    /// Of the film or a usual episode, in seconds.
    public let length: Double?
    /// Empty for a film. Specials come last.
    public let seasons: [Season]

    public var title: Title { Title(id: id, kind: kind, name: name, poster: poster) }

    /// Some add-ons only send the poster with the row that the title was in.
    public func title(from row: Title) -> Title {
        Title(id: id, kind: kind, name: name, poster: poster ?? row.poster)
    }

    public init(json: Data) throws {
        struct Page: Decodable { let meta: TitleDetails }
        self = try JSONDecoder().decode(Page.self, from: json).meta
    }
}

extension TitleDetails {
    /// The next one that is out, also in the next season. Specials are not part of the story.
    public func episode(after id: Episode.ID, now: Date) -> Episode? {
        guard let season = seasons.first(where: { $0.episodes.contains { $0.id == id } })?.number else { return nil }
        let story = seasons.filter { ($0.number == 0) == (season == 0) }.flatMap(\.episodes)
        guard let index = story.firstIndex(where: { $0.id == id }), index + 1 < story.count else { return nil }
        return story[index + 1].isOut(now: now) ? story[index + 1] : nil
    }
}

public struct Season: Sendable, Equatable, Identifiable {
    public let number: Int
    public let episodes: [Episode]
    public var id: Int { number }
    public var name: String { number == 0 ? "Specials" : "Season \(number)" }
}

public struct Episode: Sendable, Equatable, Identifiable {
    /// What add-ons are asked for, such as `tt0944947:1:2`.
    public let id: String
    public let season: Int
    public let number: Int
    public let name: String
    public let thumbnail: URL?
    public let released: Date?
    public let description: String?

    public func isOut(now: Date) -> Bool { released.map { $0 <= now } ?? true }
}

/// Something that can be played: a film or an episode.
public struct Playable: Sendable, Hashable, Codable {
    public typealias ID = String
    /// What add-ons are asked for.
    public let id: String
    public let title: Title
    /// Nothing for a film.
    public let episode: String?
    /// In seconds, if known.
    public var length: Double?
    /// What the episode is called.
    public var episodeName: String?
    /// The picture behind it. It is not saved.
    public var picture: URL?

    private enum CodingKeys: String, CodingKey { case id, title, episode, length, episodeName }

    public var kind: TitleKind { title.kind }
    public var name: String { [title.name, episode].compactMap { $0 }.joined(separator: ", ") }

    public init(film: Title, length: Double? = nil) {
        self.length = length
        id = film.id
        title = film
        episode = nil
    }

    public init(_ episode: Episode, of series: Title, length: Double? = nil) {
        // Specials can be much shorter than the series says.
        self.length = episode.season == 0 ? nil : length
        episodeName = episode.name
        id = episode.id
        title = series
        self.episode = "\(episode.season == 0 ? "Special" : "Season \(episode.season), Episode") \(episode.number)"
    }
}

extension TitleDetails: Decodable {
    private enum Key: String, CodingKey {
        case id, type, name, runtime, releaseInfo, imdbRating, genres, genre, description, background, poster, videos
    }

    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: Key.self)
        func text(_ key: Key) -> String? {
            let value = fields.lenient(LenientText.self, key)?.value.trimmingCharacters(in: .whitespacesAndNewlines)
            return value.flatMap { $0.isEmpty ? nil : $0 }
        }
        id = try fields.decode(String.self, forKey: .id)
        kind = try fields.decode(TitleKind.self, forKey: .type)
        name = try fields.decode(String.self, forKey: .name)
        description = text(.description)
        background = text(.background).flatMap(URL.init(web:))
        poster = text(.poster).flatMap(Title.posterURL)

        length = text(.runtime).flatMap(Self.seconds)

        let genres =
            (fields.lenient(LenientList<String>.self, .genres) ?? fields.lenient(LenientList<String>.self, .genre))?
            .items ?? []
        facts = [
            text(.releaseInfo), text(.runtime), genres.isEmpty ? nil : genres.prefix(3).joined(separator: ", "),
            text(.imdbRating).map { "IMDb \($0)" },
        ].compactMap { $0 }

        var seen = Set<String>()
        let episodes = (fields.lenient(LenientList<Episode>.self, .videos)?.items ?? [])
            .filter { seen.insert($0.id).inserted }
        seasons =
            kind == .film
            ? []
            : Dictionary(grouping: episodes, by: \.season)
                .map { Season(number: $0, episodes: $1.sorted { $0.number < $1.number }) }
                .sorted { ($0.number == 0 ? .max : $0.number) < ($1.number == 0 ? .max : $1.number) }
    }
}

extension TitleDetails {
    /// "103 min", "1h 43min" or "103".
    static func seconds(_ text: String) -> Double? {
        let text = text.lowercased()
        let hours = text.firstMatch(of: #/(\d{1,2})\s*h/#).flatMap { Double($0.1) } ?? 0
        let minutes = text.firstMatch(of: #/(\d{1,4})\s*(?:m|$)/#).flatMap { Double($0.1) } ?? 0
        let all = hours * 3600 + minutes * 60
        return all > 0 ? all : nil
    }
}

extension Episode: Decodable {
    private enum Key: String, CodingKey {
        case id, name, title, season, number, episode, thumbnail, released, overview, description
    }
    private struct NoNumber: Error {}

    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: Key.self)
        func number(_ key: Key) -> Int? { fields.lenient(LenientText.self, key).flatMap { Int($0.value) } }
        func text(_ key: Key) -> String? {
            fields.lenient(String.self, key).flatMap { $0.isEmpty ? nil : $0 }
        }
        id = try fields.decode(String.self, forKey: .id)
        season = number(.season) ?? 1
        guard let episode = number(.episode) ?? number(.number) else { throw NoNumber() }
        self.number = episode
        name = text(.name) ?? text(.title) ?? "Episode \(episode)"
        thumbnail = text(.thumbnail).flatMap(URL.init(web:))
        description = text(.overview) ?? text(.description)
        released = text(.released).flatMap(Self.date)
    }

    private static func date(_ text: String) -> Date? {
        (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
            ?? (try? Date(text, strategy: .iso8601))
    }
}

extension URL {
    /// Only addresses on the web, never files on the device.
    init?(web text: String) {
        guard let url = URL(string: text), ["https", "http"].contains(url.scheme?.lowercased()) else { return nil }
        self = url
    }
}
