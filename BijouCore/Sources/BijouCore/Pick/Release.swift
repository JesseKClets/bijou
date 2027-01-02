import Foundation

/// What a stream's messy name says about it. Everything here is a guess, because nobody writes names the same way.
public struct Release: Sendable, Equatable {
    public enum Resolution: Int, Sendable, Comparable {
        case low, unknown, p720, p1080, p2160, p4320
        public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    public enum Sound: Int, Sendable, Comparable {
        case stereo, unknown, surround
        /// 7.1 or Atmos.
        case more
        public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    public internal(set) var resolution = Resolution.unknown
    public internal(set) var sound = Sound.unknown
    /// 7.1, or a format that nearly always is. A 5.1 receiver can lose the surround speakers with it.
    public internal(set) var isSeven = false
    /// Such as "Dolby Atmos 7.1". Nothing if the name does not say.
    public internal(set) var soundName: String?
    /// In bytes.
    public internal(set) var size: Double?
    /// In the order of the name. Empty if it says nothing.
    public internal(set) var languages: [Language] = []
    /// Languages that are only shown as a flag. Their order means nothing.
    public internal(set) var flags: Set<Language> = []
    public internal(set) var hasManyLanguages = false
    public internal(set) var isDubbed = false
    /// Whether the debrid service has it ready. Nothing if the name does not say.
    public internal(set) var isReady: Bool?
    public internal(set) var isCinemaRecording = false
    public internal(set) var is3D = false
    public internal(set) var isSample = false
    /// Who made it.
    public internal(set) var group: String?

    /// - Parameters:
    ///   - title: The film's own name. Its words say nothing about the version.
    ///   - episode: The episode's own name, which comes after the number. So "The Chinese Restaurant" is not in Chinese.
    public init(_ stream: MediaStream, title: String, episode: String? = nil) {
        let details = (stream.details ?? "").split(whereSeparator: \.isNewline).map(String.init)
        // Lines with numbers about the torrent hold no facts about the video, only the size.
        let lines = [stream.filename].compactMap { $0 } + details.filter { !$0.contains("👤") && !$0.contains("⚙") }
        let titleWords = Set(Words.split(title))
        let episodeWords = Set(Words.split(episode ?? ""))
        // The file's own name knows best, and the add-on's label the least.
        let parts = (lines + [stream.name]).map { Words($0, title: titleWords, episode: episodeWords) }

        resolution = parts.lazy.compactMap(\.resolution).first ?? .unknown
        sound = parts.map(\.sound).filter { $0 != .unknown }.max() ?? .unknown
        if sound == .unknown, parts.contains(where: { $0.has(Self.stereo) }) { sound = .stereo }
        isSeven =
            parts.contains(where: \.isSeven)
            || (sound != .stereo && parts.contains(where: \.isUsuallySeven) && !parts.contains(where: \.isFive))
        soundName = Self.soundName(parts, isSeven: parts.contains(where: \.isSeven), isStereo: sound == .stereo)
        isCinemaRecording = parts.contains { $0.has(Self.cinema) }
        is3D = parts.contains { $0.has(Self.threeD) }
        isSample = parts.contains { $0.has(["sample"]) }
        for language in parts.flatMap(\.languages) where !languages.contains(language) { languages.append(language) }
        hasManyLanguages = parts.contains { $0.hasManyLanguages }
        isDubbed = parts.contains { $0.has(Self.dubbed) }
        flags = Self.spokenFlags(in: details)
        size = stream.size ?? Self.size(in: stream.details ?? "") ?? Self.size(in: stream.name)
        isReady = Self.isReady(stream.name)
        group = (stream.filename ?? details.first).flatMap(Self.group)
    }

    /// Short and the same for every add-on, such as "4K · Dolby 5.1 · 14 GB".
    public var label: String {
        let picture: String? =
            switch resolution {
            case .p4320: "8K"
            case .p2160: "4K"
            case .p1080: "1080p"
            case .p720: "720p"
            case .low: "Low quality"
            case .unknown: nil
            }
        let facts = [picture, soundName, size.flatMap(Self.short)].compactMap { $0 }
        return facts.isEmpty ? "Unknown version" : facts.joined(separator: " · ")
    }

    /// What else is good to know before choosing it.
    /// - Parameter wanted: The user's language. It comes first, and then English.
    public func about(for wanted: Language) -> String? {
        let all = languages + flags.subtracting(languages).sorted { $0.name < $1.name }
        let first = (wanted == .english ? [wanted] : [wanted, .english]).filter(all.contains)
        let names = (first + all.filter { !first.contains($0) }).map(\.name)
        // A long list says nothing, only whether the right one is in it.
        let spoken =
            names.count > 3
            ? names.prefix(max(first.count, 1)).joined(separator: ", ")
                + " and \(names.count - max(first.count, 1)) more"
            : names.joined(separator: ", ")
        let facts = [
            isReady == false ? "Not ready yet" : nil, isCinemaRecording ? "Cinema recording" : nil, is3D ? "3D" : nil,
            isSample ? "Sample" : nil, names.isEmpty ? nil : spoken,
            names.isEmpty && hasManyLanguages ? "More languages" : nil,
        ].compactMap { $0 }
        return facts.isEmpty ? nil : facts.joined(separator: " · ")
    }

    private static func short(_ bytes: Double) -> String? {
        guard bytes.isFinite, bytes > 0, bytes < 1e15 else { return nil }
        let gigabytes = bytes / 1_073_741_824
        if gigabytes >= 9.95 { return "\(Int(gigabytes.rounded())) GB" }
        if gigabytes < 0.95 { return "\(max(Int((bytes / 1_048_576).rounded()), 1)) MB" }
        let tenths = Int((gigabytes * 10).rounded())
        return tenths % 10 == 0 ? "\(tenths / 10) GB" : "\(tenths / 10).\(tenths % 10) GB"
    }

    private static func soundName(_ parts: [Words], isSeven: Bool, isStereo: Bool) -> String? {
        let brand =
            parts.contains(where: \.isAtmos)
            ? "Dolby Atmos" : parts.contains(where: \.isDolby) ? "Dolby" : parts.contains(where: \.isDTS) ? "DTS" : nil
        let channels = isSeven ? "7.1" : parts.contains(where: \.isFive) ? "5.1" : isStereo ? "Stereo" : nil
        let facts = [brand, channels].compactMap { $0 }
        return facts.isEmpty ? nil : facts.joined(separator: " ")
    }

    private static let stereo: Set = ["stereo", "mono", "mp3", "aac", "2ch"]
    private static let cinema: Set = [
        "cam", "camrip", "hdcam", "hdcamrip", "hqcam", "ts", "hdts", "hqts", "tsrip", "telesync", "telesynch", "tc",
        "hdtc", "telecine", "pdvd", "predvd", "predvdrip",
    ]
    private static let threeD: Set = ["3d", "sbs", "hsbs", "fsbs", "hou", "htab", "halfsbs", "halfou", "bd3d", "3dbd"]
    private static let dubbed: Set = ["dub", "dubbed", "dubbing", "multidub"]

    /// Torrentio writes `[TB+]` for ready and `[TB download]` for not ready. Others use little pictures.
    private static func isReady(_ name: String) -> Bool? {
        let services: Set = ["rd", "tb", "ad", "pm", "dl", "oc", "ed", "pkp", "pik", "st", "db", "sr"]
        func answer(_ text: Substring) -> Bool? {
            let text = text.lowercased()
            if ["uncached", "download", "⏳", "⬇"].contains(where: text.contains) { return false }
            return ["+", "⚡", "cached", "instant", "✅"].contains(where: text.contains) ? true : nil
        }
        for tag in name.split(separator: "[").compactMap({ $0.firstIndex(of: "]").map($0.prefix(upTo:)) }) {
            let service = tag.prefix { $0.isASCII && $0.isLetter }.lowercased()
            if services.contains(service) { return answer(tag) ?? false }
        }
        return answer(name.filter { $0 != "+" }[...])
    }

    private static func size(in text: String) -> Double? {
        let size = #/(\d{1,5}(?:[.,]\d{1,3})?)\s?([TGMtgm])[iI]?[bB]\b/#
        // The one behind the disk, if there is one. A season has two sizes, and the file's comes first.
        let start = text.firstIndex { $0 == "💾" || $0 == "📦" } ?? text.startIndex
        guard let found = text[start...].firstMatch(of: size) ?? text.firstMatch(of: size),
            let number = Double(found.1.replacing(",", with: ".")), number > 0
        else { return nil }
        let unit: Double =
            switch found.2.lowercased() {
            case "t": 1_099_511_627_776
            case "g": 1_073_741_824
            default: 1_048_576
            }
        return number * unit
    }

    /// Add-ons also show the languages of the subtitles as flags. So many flags, or flags next to "Multi Subs", say
    /// nothing about the sound.
    private static func spokenFlags(in lines: [String]) -> Set<Language> {
        let found = lines.filter { !$0.localizedCaseInsensitiveContains("multi sub") }.map(flags)
            .reduce(into: Set()) { $0.formUnion($1) }
        return found.count > 4 ? [] : found
    }

    private static func flags(in text: String) -> Set<Language> {
        var found = Set<Language>()
        for character in text {
            let letters = character.unicodeScalars.compactMap { scalar -> Character? in
                guard (0x1F1E6...0x1F1FF).contains(scalar.value) else { return nil }
                return UnicodeScalar(scalar.value - 0x1F1E6 + 65).map(Character.init)
            }
            if letters.count == 2, let language = Words.countries[String(letters)].flatMap({ Language($0) }) {
                found.insert(language)
            }
        }
        return found
    }

    private static func group(_ name: String) -> String? {
        let name = name.replacing(#/\.(mkv|mp4|avi|m4v|ts|m2ts|webm)$/#.ignoresCase(), with: "")
        guard let dash = name.lastIndex(of: "-") else { return nil }
        let group = name[name.index(after: dash)...]
        guard (2...20).contains(group.count), group.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }),
            group.contains(where: \.isLetter),
            // "WEB-DL" and "Blu-ray" at the end are not people.
            !["dl", "ray", "rip", "hd", "ma", "sub", "subs"].contains(group.lowercased())
        else { return nil }
        return group.lowercased()
    }
}

/// One line of a name, in words.
struct Words {
    private let all: [String]
    /// Without the words of the film's own name, unless they come after the year or the quality.
    /// So the film "Cam" is not a cinema recording, and "Cam 2018 CAM" is.
    private let telling: [String]

    init(_ line: String, title: Set<String>, episode: Set<String> = []) {
        let line = line.replacing(#/\.(mkv|mp4|avi|m4v|ts|m2ts|webm)\s*$/#.ignoresCase(), with: "")
            .replacing(#/\d+(?:[.,]\d+)?\s?[TGMKtgmk][iI]?[bB]\b/#, with: " ")
        all = Self.split(line)
        let start =
            all.firstIndex { word in
                !title.contains(word)
                    && (Self.resolution(word) != nil || word.wholeMatch(of: #/(19|20)\d\d|s\d+e\d+/#) != nil)
            } ?? all.endIndex
        telling = all.enumerated()
            .filter { ($0.offset > start || !title.contains($0.element)) && !episode.contains($0.element) }
            .map(\.element)
    }

    static func split(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    func has(_ words: Set<String>) -> Bool { telling.contains(where: words.contains) }

    // MARK: Picture

    /// The exact number wins: "1080p 4K-BDRip" is 1080p.
    var resolution: Release.Resolution? {
        telling.lazy.compactMap(Self.resolution).first
            ?? (has(["4k", "uhd", "4klight"]) ? .p2160 : has(["8k"]) ? .p4320 : has(["fhd"]) ? .p1080 : nil)
    }

    private static func resolution(_ word: String) -> Release.Resolution? {
        guard let last = word.last, last == "p" || last == "i", let lines = Int(word.dropLast()) else { return nil }
        return switch lines {
        case 4320: .p4320
        case 2160: .p2160
        case 1080, 1440: .p1080
        case 720: .p720
        case 240...576: .low
        default: nil
        }
    }

    // MARK: Sound

    private static let codecs: Set = [
        "", "dd", "ddp", "ddpa", "dda", "dts", "dtsx", "ma", "hd", "hdma", "aac", "acc", "ac3", "eac3", "truehd",
        "opus",
        "flac", "pcm", "lpcm", "x", "atmos",
    ]

    var sound: Release.Sound {
        if has(["atmos", "atmo", "ddpa", "ddpa5", "dtsx", "ddp71", "dd71", "8ch"]) || channels("7")
            || zip(telling, telling.dropFirst()).contains(where: { $0 == ("dts", "x") })
        {
            return .more
        }
        if isFive { return .surround }
        // Old films can have DTS in mono.
        if channels("2", "0") || channels("1", "0") { return .stereo }
        return has(["truehd", "dts", "dtshd"]) ? .surround : .unknown
    }

    var isSeven: Bool { channels("7") || has(["ddp71", "dd71", "8ch"]) }
    var isFive: Bool { channels("5") || has(["ddp51", "dd51", "aac51", "6ch"]) }
    var isAtmos: Bool { has(["atmos", "atmo", "ddpa", "ddpa5"]) }
    /// Also "ddp5", from "DDP5.1".
    var isDolby: Bool { isMade(["dd", "ddp", "ddpa", "dda", "ac3", "eac3", "truehd"]) }
    var isDTS: Bool { isMade(["dts", "dtsx", "dtshd"]) }
    private func isMade(_ codecs: Set<String>) -> Bool {
        telling.contains { word in
            codecs.contains(word)
                || ["5", "7", "2", "1", "51", "71", "20"].contains { end in
                    word.hasSuffix(end) && codecs.contains(String(word.dropLast(end.count)))
                }
        }
    }
    var isUsuallySeven: Bool {
        has(["truehd", "dtsx"]) || zip(telling, telling.dropFirst()).contains { $0 == ("dts", "x") }
    }

    /// "DDP5.1" and "MA 5 1" both become a word that ends in 5, and then a 1.
    private func channels(_ front: Character, _ bass: String = "1") -> Bool {
        zip(telling, telling.dropFirst()).contains { first, second in
            first.last == front && Self.codecs.contains(String(first.dropLast()))
                && (second == bass || second == bass + "ch")
        }
    }

    // MARK: Language

    var hasManyLanguages: Bool {
        if has(["multi", "multidub", "dual"])
            // German releases say "DL" for two languages, but "WEB-DL" is something else.
            || zip([""] + telling, telling).contains(where: { $0 != "web" && $1 == "dl" })
        {
            // "Multi Subs" says nothing about the sound.
            return !zip(telling, telling.dropFirst()).contains { $0 == "multi" && Self.subtitles.contains($1) }
        }
        return false
    }

    /// The spoken ones. What comes right after "sub" is about subtitles.
    var languages: [Language] {
        var found: [Language] = []
        var isSubtitle = false
        for (index, word) in telling.enumerated() {
            if Self.subtitles.contains(word) {
                isSubtitle = true
                continue
            }
            guard let code = Self.names[word] else {
                // Russian sites put the Russian name first, and with it the Russian sound.
                if word.unicodeScalars.contains(where: { (0x400...0x4FF).contains($0.value) }), found.isEmpty {
                    found += [Language("ru")].compactMap { $0 }
                }
                isSubtitle = false
                continue
            }
            let isOriginal = index > 0 && telling[index - 1] == "original"
            let isBeforeSubtitle =
                !isOriginal && index + 1 < telling.count && Self.subtitles.contains(telling[index + 1])
            if !isSubtitle, !isBeforeSubtitle, let language = Language(code) { found.append(language) }
        }
        return found
    }

    private static let subtitles: Set = [
        "sub", "subs", "subbed", "subtitle", "subtitles", "esub", "esubs", "msubs", "multisub", "multisubs", "napisy",
        "titulky", "legendado", "subita", "softsubs", "hardsub",
    ]

    /// Short codes that are also normal words, such as "fin" and "dan", are left out.
    private static let names = [
        "eng": "en", "english": "en", "ita": "it", "italian": "it", "italiano": "it", "fre": "fr", "fra": "fr",
        "french": "fr", "truefrench": "fr", "vff": "fr", "vfi": "fr", "vfq": "fr", "vf2": "fr", "ger": "de",
        "german": "de", "deutsch": "de", "esp": "es", "spanish": "es", "castellano": "es", "latino": "es", "lat": "es",
        "espanol": "es", "español": "es", "rus": "ru", "mvo": "ru", "avo": "ru", "dvo": "ru", "russian": "ru",
        "ukr": "uk", "ukrainian": "uk", "hin": "hi",
        "hindi": "hi", "tamil": "ta", "telugu": "te", "malayalam": "ml", "kannada": "kn", "bengali": "bn",
        "pol": "pl", "polish": "pl", "lektor": "pl", "pl": "pl", "pldub": "pl", "dubpl": "pl", "dublado": "pt",
        "dublagem": "pt", "portuguese": "pt",
        "portugues": "pt", "dutch": "nl", "nld": "nl", "flemish": "nl", "danish": "da", "swedish": "sv", "swe": "sv",
        "norwegian": "no", "finnish": "fi", "czech": "cs", "cze": "cs", "cz": "cs", "slovak": "sk", "hungarian": "hu",
        "hun": "hu",
        "romanian": "ro", "greek": "el", "turkish": "tr", "tur": "tr", "arabic": "ar", "hebrew": "he", "persian": "fa",
        "japanese": "ja", "jpn": "ja", "jap": "ja", "korean": "ko", "kor": "ko", "chinese": "zh", "chi": "zh",
        "mandarin": "zh", "cantonese": "zh", "thai": "th", "vietnamese": "vi", "indonesian": "id",
    ]

    static let countries = [
        "GB": "en", "US": "en", "AU": "en", "CA": "en", "IT": "it", "FR": "fr", "DE": "de", "AT": "de", "ES": "es",
        "MX": "es", "AR": "es", "RU": "ru", "UA": "uk", "IN": "hi", "PL": "pl", "PT": "pt", "BR": "pt", "NL": "nl",
        "DK": "da", "SE": "sv", "NO": "no", "FI": "fi", "CZ": "cs", "SK": "sk", "HU": "hu", "RO": "ro", "GR": "el",
        "TR": "tr", "SA": "ar", "AE": "ar", "IL": "he", "IR": "fa", "JP": "ja", "KR": "ko", "CN": "zh", "TW": "zh",
        "HK": "zh", "TH": "th", "VN": "vi", "ID": "id", "BG": "bg", "RS": "sr", "HR": "hr", "SI": "sl", "LT": "lt",
        "LV": "lv", "EE": "et",
    ]
}
