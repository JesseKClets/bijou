import Foundation

/// A language, however a file or an add-on writes it: `en`, `eng`, `en-US` and `ENG` are the same.
public struct Language: Sendable, Hashable {
    public let code: String

    public init?(_ text: String?) {
        let first = text?.trimmingCharacters(in: .whitespaces).lowercased().split { $0 == "-" || $0 == "_" }.first
        guard let first, (2...3).contains(first.count), first.allSatisfy({ $0.isASCII && $0.isLetter }),
            // The last one means "the original", and does not say which.
            !["und", "zxx", "mis", "mul", "qaa"].contains(first)
        else { return nil }
        let short = String(first)
        code = Self.old[short] ?? Locale.LanguageCode(short).identifier(.alpha2) ?? short
    }

    /// For codes in the app itself.
    public init(known code: String) { self.code = code }

    public var name: String { Locale(identifier: "en").localizedString(forLanguageCode: code) ?? code.uppercased() }

    /// In the language itself, such as "Nederlands".
    var ownName: String { Locale(identifier: code).localizedString(forLanguageCode: code) ?? name }

    /// Older codes that video files still use, and the ones subtitle sites made up.
    private static let old = [
        "alb": "sq", "arm": "hy", "baq": "eu", "bur": "my", "chi": "zh", "cze": "cs", "dut": "nl", "fre": "fr",
        "geo": "ka", "ger": "de", "gre": "el", "ice": "is", "mac": "mk", "may": "ms", "per": "fa", "rum": "ro",
        "slo": "sk", "wel": "cy", "pob": "pt", "zht": "zh", "zhe": "zh", "scc": "sr", "scr": "hr",
    ]
}

extension Language: Codable {
    private struct Unknown: Error {}

    public init(from decoder: any Decoder) throws {
        guard let language = Self(try decoder.singleValueContainer().decode(String.self)) else { throw Unknown() }
        self = language
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(code)
    }
}
