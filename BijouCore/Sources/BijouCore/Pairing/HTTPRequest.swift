import Foundation

/// The little bit of HTTP that the pairing page needs.
public struct HTTPRequest: Sendable, Equatable {
    public enum Parsed: Sendable, Equatable { case incomplete, invalid, complete(HTTPRequest) }

    public let method: String
    public let path: String
    public let body: Data

    private static let limit = 64 * 1024

    /// Reads what has come in so far.
    public static func parse(_ data: Data) -> Parsed {
        guard data.count <= limit else { return .invalid }
        guard let end = data.range(of: Data("\r\n\r\n".utf8)) else { return .incomplete }
        let lines = String(decoding: data[data.startIndex..<end.lowerBound], as: UTF8.self)
            .components(separatedBy: "\r\n")
        let first = (lines.first ?? "").split(separator: " ")
        guard first.count == 3, first[2].hasPrefix("HTTP/1.") else { return .invalid }

        var length = 0
        for line in lines.dropFirst() {
            let field = line.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard field.count == 2, field[0].lowercased() == "content-length" else { continue }
            guard let value = Int(field[1]), (0...limit).contains(value) else { return .invalid }
            length = value
        }
        let body = data[end.upperBound...]
        guard body.count >= length else { return .incomplete }
        return .complete(
            HTTPRequest(method: String(first[0]), path: String(first[1]), body: Data(body.prefix(length))))
    }

    /// One field of a submitted web form.
    public func formField(_ name: String) -> String? {
        for pair in String(decoding: body, as: UTF8.self).split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                .map { $0.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? "" }
            if parts.count == 2, parts[0] == name { return parts[1] }
        }
        return nil
    }
}
