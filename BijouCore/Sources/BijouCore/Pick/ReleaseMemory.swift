import Foundation

/// Which version of each film and episode was played. It only keeps codes made from the name, never the name or a link.
public struct ReleaseMemory: Sendable, Equatable {
    private struct Entry: Sendable, Equatable, Codable {
        let playable: String
        let title: Title.ID
        let version: String
        let family: String?
        let maker: String?
        /// Only if it spoke another language than the user wants, and was played anyway.
        let language: Language?
    }

    /// What was played before, for one film or episode.
    public struct Before: Sendable, Equatable {
        static let unknown = 3
        var version: String?
        var family: String?
        var maker: String?

        public init() {}

        /// 0 is the same version, 1 and 2 the same release of another episode.
        func rank(of stream: MediaStream, _ release: Release) -> Int {
            if let version, version == stream.versionCode { return 0 }
            if let family, family == stream.familyCode { return 1 }
            if let maker, maker == release.makerCode { return 2 }
            return Self.unknown
        }
    }

    static let limit = 300
    /// The newest first.
    private var entries: [Entry] = []

    public init() {}

    public init(json: Data) throws {
        entries = try JSONDecoder().decode(LenientList<Entry>.self, from: json).items
    }

    public func json() throws -> Data { try JSONEncoder().encode(entries) }

    public mutating func remember(_ stream: MediaStream, for playable: Playable, in language: Language? = nil) {
        entries.removeAll { $0.playable == playable.id }
        entries.insert(
            Entry(
                playable: playable.id, title: playable.title.id, version: stream.versionCode,
                family: stream.familyCode, maker: Release(stream, title: playable.title.name).makerCode,
                language: language), at: 0)
        entries.removeLast(max(entries.count - Self.limit, 0))
    }

    /// The other language that was fine last time, such as the original one of a Korean series.
    public func language(_ playable: Playable) -> Language? {
        entries.first { $0.title == playable.title.id }?.language
    }

    public func before(_ playable: Playable) -> Before {
        var before = Before()
        before.version = entries.first { $0.playable == playable.id }?.version
        let last = entries.first { $0.title == playable.title.id }
        before.family = last?.family
        before.maker = last?.maker
        return before
    }
}

extension MediaStream {
    /// The same after the add-on's list changed. The number of people who share it does change, so it is not in here.
    fileprivate var versionCode: String {
        let name = filename ?? details?.split(whereSeparator: \.isNewline).first.map(String.init) ?? name
        return code(name + "|" + (Release(self, title: "").size.map { "\(Int($0 / 1_000_000))" } ?? ""))
    }

    fileprivate var familyCode: String? { family.map(code) }
}

extension Release {
    fileprivate var makerCode: String? { group.map { code("\($0)|\(resolution)") } }
}

/// FNV-1a. Swift's own hash is different after every start.
private func code(_ text: String) -> String {
    let hash = text.utf8.reduce(0xcbf2_9ce4_8422_2325 as UInt64) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
    return String(hash, radix: 36)
}
