import Foundation

/// A track or subtitle file with its name in a menu. No two in one menu are the same.
public struct Named<Item: Sendable & Equatable>: Sendable, Equatable {
    public let item: Item
    public let name: String

    /// Equal names get a number.
    fileprivate static func list(_ items: [(Item, String)], numbersFirst: Set<String> = []) -> [Self] {
        let counts = Dictionary(grouping: items, by: \.1).mapValues(\.count)
        var used: [String: Int] = [:]
        return items.map { item, name in
            let number = used[name, default: 0] + 1
            used[name] = number
            guard counts[name, default: 1] > 1 else { return Self(item: item, name: name) }
            if numbersFirst.contains(name) { return Self(item: item, name: "\(name) \(number)") }
            return Self(item: item, name: number == 1 ? name : "\(name) (\(number))")
        }
    }
}

/// What a title says about the kind of track.
struct Marks {
    static let forced: Set = ["forced"]
    static let hearing: Set = ["sdh", "cc", "hi"]

    let isForced: Bool
    let isHearingImpaired: Bool
    let isCommentary: Bool

    init(_ title: String?, language: Language?, isSound: Bool) {
        let words = Set((title ?? "").lowercased().split { !$0.isLetter }.map(String.init))
        isForced = !words.isDisjoint(with: Self.forced)
        // "HI" is also Hindi.
        let canBeHindi = isSound || language == nil || language?.code == "hi"
        isHearingImpaired = !words.isDisjoint(with: canBeHindi ? Self.hearing.subtracting(["hi"]) : Self.hearing)
        isCommentary = title?.localizedCaseInsensitiveContains("comment") == true
    }
}

extension MediaTrack {
    static let longest = 56
    /// Leaves space for a number and "(Default)".
    fileprivate static let room = longest - 15
    private static let commentary = "Commentary"

    public static func named(_ tracks: [MediaTrack]) -> [Named<MediaTrack>] {
        let counts = Dictionary(grouping: tracks, by: \.label).mapValues(\.count)
        // Two DTS tracks are often DTS-HD and the normal one.
        return Named.list(
            tracks.map {
                let name = counts[$0.label, default: 1] > 1 ? $0.label(isExact: true) : $0.label
                return ($0, $0.isDefault && tracks.count > 1 ? name + " (Default)" : name)
            },
            numbersFirst: [commentary])
    }

    /// What a menu shows, such as "English - Dolby Digital 5.1" or "Dutch - Forced".
    public var label: String { label(isExact: false) }

    private func label(isExact: Bool) -> String {
        if isCommentary { return Self.commentary }
        // Not the chunks that are a website or the name of the file.
        let chunks = (title ?? "").split(whereSeparator: \.isWhitespace).filter { chunk in
            chunk.count { $0 == "." } < 2 || !chunk.contains(where: \.isLetter)
        }
        var words = Self.words(chunks.joined(separator: " "))
        let isAtmos = words.contains { Self.plain($0) == "atmos" }
        let said = Marks.forced.union(isHearingImpaired ? Marks.hearing : []).union(["atmos"])
        words = Self.withoutNoise(words.filter { !said.contains(Self.plain($0)) })

        // Some files only give the language in the title.
        let language =
            language ?? (words.count == 1 ? Language(words[0]).flatMap { $0.code.count == 2 ? $0 : nil } : nil)
        if let language {
            let names = Set([language.name, language.ownName].flatMap(Self.words).map(Self.plain))
            words.removeAll { names.contains(Self.plain($0)) || Language($0) == language }
        }

        var parts = [language?.name].compactMap { $0 }
        var ends: [String] = []
        if let sound, !sound.isEmpty {
            let speakers = sound.split(separator: " ").last.map(String.init) ?? ""
            let title = (title ?? "").lowercased()
            if isAtmos, sound.hasPrefix("Dolby") || sound.hasPrefix("TrueHD") {
                let speakers = sound.replacing(#/(Dolby Digital Plus|Dolby Digital|Dolby|TrueHD) ?/#, with: "")
                ends.append(speakers.isEmpty ? "Dolby Atmos" : "Dolby Atmos \(speakers)")
            } else if isExact, sound.hasPrefix("DTS"), title.contains(#/dts[-: ]?x\b/#) {
                ends.append("DTS:X \(speakers)")
            } else if isExact, sound.hasPrefix("DTS"), title.contains(#/dts[- ]?hd|\bma\b/#) {
                ends.append("DTS-HD \(speakers)")
            } else {
                ends.append(sound)
            }
        }
        if isForced { ends.append("Forced") }
        if isHearingImpaired { ends.append("SDH") }
        let rest = words.joined(separator: " ")
        if !rest.isEmpty {
            let room = Self.room - (parts + ends).reduce(0) { $0 + $1.count + 3 }
            if let short = rest.shortened(to: room) { parts.append(short) }
        }
        if parts.isEmpty { parts = ["Unknown"] }
        return (parts + ends).joined(separator: " - ")
    }

    private static func words(_ text: String) -> [String] {
        text.split { $0.isWhitespace || "()[]{}/|,;·•_-–—@:".contains($0) }.map(String.init)
    }

    private static func plain(_ word: String) -> String { word.lowercased() }

    /// Without what the file's facts say already: the format, the speakers and the bit rate.
    private static func withoutNoise(_ words: [String]) -> [String] {
        var kept: [String] = []
        for word in words {
            let plain = plain(word)
            if units.contains(plain) {
                // "1509 kb/s" in pieces.
                if kept.last?.allSatisfy(\.isNumber) == true { kept.removeLast() }
                continue
            }
            // "HE-AAC", but not "HE" for Hebrew.
            if plain == "he", words.contains(where: { Self.plain($0) == "aac" }) { continue }
            if noise.contains(plain) || plain.wholeMatch(of: facts) != nil { continue }
            kept.append(word)
        }
        // "E-AC-3" and "DTS-HD MA" leave loose letters behind.
        return kept.allSatisfy { $0.count == 1 && $0.first?.isASCII == true } ? [] : kept
    }

    private static let units: Set = ["kbps", "kb", "kbit", "mbps", "khz", "hz", "bit", "bits", "ch", "channels"]
    private static let noise: Set = [
        "aac", "aac2.0", "aac5.1", "lc", "ac3", "ac", "eac3", "e", "dd", "dd+", "ddp", "dolby", "digital",
        "digital+", "plus", "truehd", "true", "hd", "dts", "dtshd", "ma", "hra", "x", "master", "flac", "opus", "mp3",
        "pcm", "lpcm", "vorbis", "stereo", "mono", "surround", "audio", "track", "sound", "default", "s", "srt",
        "subrip", "ass", "ssa", "pgs", "sup", "vobsub", "sub", "subs", "subtitle", "subtitles", "full", "und",
        "undetermined",
    ]
    /// "5.1", "DDP5.1", "5.1ch", "640kbps", "48khz" and "24bit".
    private static var facts: Regex<Substring> {
        #/[a-z+]{0,4}\d\.\d(?:ch)?|\d+(?:\.\d+)?(?:ch|kbps|mbps|kb|khz|hz|bit|bits|k)/#
    }
}

extension SubtitleFile {
    /// - Parameter files: In one language, the best first.
    public static func named(_ files: [SubtitleFile]) -> [Named<SubtitleFile>] {
        Named.list(
            files.enumerated().map { ($1, $1.release.flatMap(shortName) ?? "Subtitles \($0 + 1)") })
    }

    /// "Home.Alone.1990.720p.BluRay-ABC.srt" is "720p BluRay-ABC". Everyone knows which film is on.
    private static func shortName(_ release: String) -> String? {
        let words = release.replacing(#/\.(srt|sub|ass|ssa|vtt|txt)\s*$/#.ignoresCase(), with: "")
            .split { $0 == "." || $0 == "_" || $0.isWhitespace }.map(String.init)
        let start = words.lastIndex {
            $0.lowercased().wholeMatch(of: #/[(\[]?(?:19|20)\d\d[)\]]?|s\d+e\d+|\d{1,2}x\d\d/#) != nil
        }
        let rest =
            start.map { words[($0 + 1)...] }.flatMap {
                $0.contains { $0.count > 2 && !$0.lowercased().hasPrefix("cd") } ? $0 : nil
            } ?? words[...]
        let name = rest.joined(separator: " ")
        guard name.count > MediaTrack.room else { return name.isEmpty ? nil : name }
        // Who made it is at the end, and that is what tells two files apart.
        return name.prefix(MediaTrack.room - 15) + "…" + name.suffix(14)
    }
}

extension String {
    /// Nothing if there is hardly any room.
    fileprivate func shortened(to length: Int) -> String? {
        if count <= length { return isEmpty ? nil : self }
        return length < 8 ? nil : prefix(length - 1).trimmingCharacters(in: .whitespaces) + "…"
    }
}
