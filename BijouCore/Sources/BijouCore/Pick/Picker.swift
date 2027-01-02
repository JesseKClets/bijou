import Foundation

/// One version to play, and a few words if it is not what the user asked for.
public struct Pick: Sendable, Equatable {
    public let stream: MediaStream
    public let note: String?
    /// Why Bijou picked it, in one line.
    public var why = ""
}

/// Puts the versions of one film or episode in the order to try them.
public struct Picker: Sendable {
    /// A version may need this part of the speed. The rest is for bad moments.
    static let share = 0.6

    public var settings: PickSettings
    /// The film's own name.
    public var title: String
    /// The episode's own name.
    public var episode: String?
    /// Of the film, in seconds.
    public var length: Double?
    /// In bits per second.
    public var speed: Double?
    /// What was played before.
    public var before: ReleaseMemory.Before

    public init(
        settings: PickSettings, title: String, episode: String? = nil, length: Double? = nil, speed: Double? = nil,
        before: ReleaseMemory.Before = .init()
    ) {
        self.settings = settings
        self.title = title
        self.episode = episode
        self.length = length
        self.speed = speed
        self.before = before
    }

    /// The best first. What should never start by itself is left out.
    /// - Parameter lists: One per add-on, in the user's order.
    public func ranked(_ lists: [[MediaStream]]) -> [Pick] {
        lists.joined().enumerated()
            .compactMap { order, stream in judge(stream, order: order) }
            .sorted { $0.key.lexicographicallyPrecedes($1.key) }
            .map(\.pick)
    }

    /// The pick and a few others that are really different, because most versions look the same.
    /// - Parameter picks: In the order of `ranked`.
    public func highlights(of picks: [Pick], count: Int = 5) -> [Pick] {
        var seen = Set<String>()
        // Two add-ons can have the same link.
        var links = Set<URL>()
        // Not lazy: that would ask twice, and then nothing is new.
        let different = picks.filter {
            links.insert($0.stream.url).inserted && seen.insert(Release($0.stream, title: title).label).inserted
        }
        return Array(different.prefix(count))
    }

    /// Everything from one add-on, what fits best first. What Bijou would never pick is at the end.
    /// - Parameter picks: In the order of `ranked`.
    public static func arranged(_ streams: [MediaStream], by picks: [Pick]) -> [MediaStream] {
        let places = Dictionary(picks.enumerated().map { ($1.stream.url, $0) }, uniquingKeysWith: min)
        return streams.enumerated()
            .sorted { (places[$0.element.url] ?? .max, $0.offset) < (places[$1.element.url] ?? .max, $1.offset) }
            .map(\.element)
    }

    /// For a film that keeps stopping to load. Nothing if there is no clearly smaller version.
    public func smaller(than current: MediaStream, in lists: [[MediaStream]]) -> Pick? {
        var picker = self
        picker.before = .init()
        let now = Release(current, title: title)
        return picker.ranked(lists).first { pick in
            let other = Release(pick.stream, title: title)
            if let size = now.size, let smaller = other.size { return smaller <= size * 0.7 }
            return now.resolution != .unknown && other.resolution != .unknown && other.resolution < now.resolution
        }
    }

    private func judge(_ stream: MediaStream, order: Int) -> (key: [Double], pick: Pick)? {
        let release = Release(stream, title: title, episode: episode)
        guard release.isReady != false, !release.isSample else { return nil }

        let need = length.flatMap { length in release.size.map { $0 * 8 / max(length, 1) } }
        let isTooHeavy = need.flatMap { need in speed.map { need > $0 * Self.share } } ?? false
        let most: Release.Resolution = settings.quality == .p2160 ? .p2160 : .p1080
        let isTooSharp = release.resolution > most

        // Exactly what the user watched before is fine, also if Bijou would not have picked it.
        // Except 7.1 on 5.1 speakers, because there the surrounds stay silent.
        let isWrongSound = settings.speakers == .surround && release.isSeven
        let familiar = isWrongSound ? ReleaseMemory.Before.unknown : before.rank(of: stream, release)
        let isSame = familiar == 0 || (familiar < ReleaseMemory.Before.unknown && !isTooHeavy && !isTooSharp)
        let language = languageRank(release)
        guard familiar == 0 || (!release.isCinemaRecording && !release.is3D && language != nil) else { return nil }

        let key: [Double] = [
            isSame ? Double(familiar) : Double(ReleaseMemory.Before.unknown),
            isTooHeavy ? 1 : 0,
            isTooHeavy ? need ?? 0 : 0,  // the lightest is the closest
            isTooSharp ? 1 : 0,
            Double(language ?? 0),
            need == nil && length != nil && speed != nil ? 1 : 0,
            -soundRank(release),
            isOverSize(release, need) ? 1 : 0,
            -Double(release.resolution.rawValue),
            settings.fileSize == .best ? -(release.size ?? 0) : 0,
            Double(order),
        ]
        let note: String? =
            if isSame { nil } else if isTooHeavy {
                "May stop to load"
            } else if isTooSharp {
                settings.quality == .p2160 ? "No 4K version" : "No 1080p version"
            } else if isWrongSound {
                "No 5.1 version"
            } else if settings.speakers == .surround || settings.speakers == .atmos, release.sound < .surround {
                release.sound == .stereo ? "No 5.1 version" : "Maybe not 5.1"
            } else { nil }
        let why =
            if let note {
                note
            } else if familiar == 0 {
                "You watched this one before"
            } else if isSame {
                "Like the one you watched before"
            } else if speed != nil, need != nil {
                "Fits your TV, speakers and connection"
            } else {
                "Fits your TV and speakers"
            }
        return (key, Pick(stream: stream, note: note, why: why))
    }

    private func soundRank(_ release: Release) -> Double {
        switch settings.speakers {
        case .tv, .two: 0
        // Any 5.1 first, and 7.1 only before stereo.
        case .surround: release.isSeven ? 0.5 : Double(min(release.sound, .surround).rawValue)
        case .atmos: Double(release.sound.rawValue)
        }
    }

    /// Which sound track a video starts with, the best first: what the user chose for this film, then their own
    /// language, and English because nearly everything is made in it. Without any of these the file decides.
    public func spoken(chosen: Language?) -> [Language] {
        var found: [Language] = []
        for language in [chosen, settings.language, .english].compactMap({ $0 }) where !found.contains(language) {
            found.append(language)
        }
        return found
    }

    /// What the video speaks, if that is surely not what the user wants. Names often leave it out, the tracks do not.
    /// - Parameters:
    ///   - sounds: The tracks inside the video.
    ///   - accepted: Fine as well, so one of these is the answer if it is there.
    public func otherLanguage(in sounds: [MediaTrack], accepting accepted: Set<Language> = []) -> Language? {
        let spoken = sounds.filter { !$0.isCommentary }.map(\.language)
        guard !spoken.contains(nil), !spoken.contains(settings.language), !spoken.contains(.english) else { return nil }
        return spoken.compactMap { $0 }.first(where: accepted.contains) ?? spoken.first ?? nil
    }

    /// 0 is right, higher is less sure, and nothing means dubbed in another language.
    private func languageRank(_ release: Release) -> Int? {
        let wanted = settings.language
        let all = release.flags.union(release.languages)
        if all.contains(wanted) {
            // The first language in the name is what plays first.
            return release.languages.first.map { $0 == wanted } ?? true ? 0 : 1
        }
        // Nearly everything is made in English, so a version that says nothing else is not dubbed.
        let other = wanted == .english ? 0 : 1
        if all.isEmpty { return release.isDubbed ? 2 : other }
        if all.contains(.english), wanted != .english {
            return release.languages.first.map { $0 == .english } ?? true ? 1 : 2
        }
        return release.hasManyLanguages ? 2 : nil
    }

    /// For people who chose smaller files.
    private func isOverSize(_ release: Release, _ need: Double?) -> Bool {
        guard settings.fileSize == .smaller, let need else { return false }
        return need > (release.resolution >= .p2160 ? 25_000_000 : 10_000_000)
    }
}

/// Goes through the versions until one plays.
public struct Tries: Sendable {
    public static let limit = 3
    private var tried: Set<URL> = []

    public init() {}

    public var hasTried: Bool { !tried.isEmpty }
    public func hasTried(_ stream: MediaStream) -> Bool { tried.contains(stream.url) }
    public var isOver: Bool { tried.count >= Self.limit }

    /// Nothing after three tries, or if there is nothing left.
    public mutating func next(_ picks: [Pick]) -> Pick? {
        guard !isOver, let pick = picks.first(where: { !tried.contains($0.stream.url) }) else {
            return nil
        }
        tried.insert(pick.stream.url)
        return pick
    }

    /// Add-ons play a short clip with a message when the real video is not there.
    public static func isWaitingClip(_ duration: Double, length: Double?) -> Bool {
        guard duration.isFinite, duration > 0 else { return false }
        return duration < (length.map { min($0 / 4, 600) } ?? 120)
    }
}
