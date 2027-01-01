import Foundation

/// The address of an add-on's manifest. It can contain a key, so never show or log it in full: use `hidden`.
public struct AddonAddress: Sendable, Hashable {
    public enum Problem: Error, Sendable, Equatable { case empty, notALink }

    public let url: URL

    /// Cleans up a pasted link: `stremio://`, spaces, `/configure`, and characters that need escaping.
    public init(pasted text: String) throws {
        var link = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !link.isEmpty else { throw Problem.empty }
        // Long links sometimes get line breaks when copied.
        link.removeAll { $0.isNewline }
        if let scheme = link.range(of: "stremio://", options: [.anchored, .caseInsensitive]) {
            link.replaceSubrange(scheme, with: "https://")
        } else if link.range(of: "^[A-Za-z][A-Za-z0-9+.-]*://", options: .regularExpression) == nil {
            link = "https://" + link
        }
        if let hash = link.firstIndex(of: "#") { link = String(link[..<hash]) }

        var parts = link.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        while parts[0].hasSuffix("/") { parts[0].removeLast() }
        if parts[0].hasSuffix("/configure") { parts[0].removeLast("/configure".count) }
        if !parts[0].hasSuffix("/manifest.json") { parts[0] += "/manifest.json" }

        guard let url = URL(string: Self.escapeInvalid(parts.joined(separator: "?"))),
            let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
            // Spaces end up as % in the host, so this also stops ordinary sentences.
            let host = url.host()?.lowercased(), !host.contains("%"), host != "manifest.json",
            host.contains(".") || host.contains(":") || host == "localhost"
        else { throw Problem.notALink }
        self.url = url
    }

    /// Safe to show: where the add-on lives, without the part that can hold a key.
    public var hidden: String { url.host() ?? "add-on" }

    /// The address of something the add-on offers, such as `/catalog/movie/top/genre=Drama.json`.
    public func request(
        _ resource: String, type: String, id: String, extra: [(name: String, value: String)] = []
    ) -> URL? {
        var path = [resource, type, id].map(Self.escape).joined(separator: "/")
        if !extra.isEmpty {
            path += "/" + extra.map { "\(Self.escape($0.name))=\(Self.escape($0.value))" }.joined(separator: "&")
        }
        let parts = url.absoluteString.split(separator: "?", maxSplits: 1)
        guard let manifest = parts.first, manifest.hasSuffix("/manifest.json") else { return nil }
        let query = parts.count > 1 ? "?" + parts[1] : ""
        return URL(string: manifest.dropLast("manifest.json".count) + path + ".json" + query)
    }

    private static let plain = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~".utf8)
    private static let reserved = Set(":/?#[]@!$&'()*+,;=".utf8)
    private static let hex = Set("0123456789abcdefABCDEF".utf8)

    /// Escapes everything special, for one piece of a path.
    private static func escape(_ text: String) -> String {
        text.utf8.map { plain.contains($0) ? String(UnicodeScalar($0)) : percent($0) }.joined()
    }

    /// Escapes only what may not be in a link at all. What is escaped already stays as it is.
    private static func escapeInvalid(_ link: String) -> String {
        let bytes = Array(link.utf8)
        return bytes.indices.map { index in
            let byte = bytes[index]
            let isEscape =
                byte == UInt8(ascii: "%") && index + 2 < bytes.count
                && hex.contains(bytes[index + 1]) && hex.contains(bytes[index + 2])
            return isEscape || plain.contains(byte) || reserved.contains(byte)
                ? String(UnicodeScalar(byte)) : percent(byte)
        }.joined()
    }

    private static func percent(_ byte: UInt8) -> String {
        let digits = String(byte, radix: 16, uppercase: true)
        return "%" + (digits.count == 1 ? "0" : "") + digits
    }
}

extension AddonAddress: Codable {
    public init(from decoder: any Decoder) throws {
        try self.init(pasted: decoder.singleValueContainer().decode(String.self))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(url.absoluteString)
    }
}
