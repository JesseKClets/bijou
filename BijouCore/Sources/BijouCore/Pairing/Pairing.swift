import Foundation

/// One attempt to send a link from a phone to the TV. The code works once, for ten minutes.
public struct Pairing: Sendable {
    public enum Answer: Sendable, Equatable {
        /// Show the page with the paste field.
        case form
        /// Show the page again, and say what is wrong.
        case badLink(AddonAddress.Problem)
        /// The TV takes over from here.
        case received(AddonAddress)
        /// The code was used already, or is too old.
        case expired
        case notFound
    }

    public static let lifetime: TimeInterval = 10 * 60

    public let code: String
    public let expires: Date
    private var isUsed = false

    public init(now: Date) {
        // Without characters that look alike.
        let letters = Array("abcdefghjkmnpqrstuvwxyz23456789")
        code = String((0..<10).compactMap { _ in letters.randomElement() })
        expires = now.addingTimeInterval(Self.lifetime)
    }

    public mutating func answer(_ request: HTTPRequest, now: Date) -> Answer {
        guard request.path == "/" + code else { return .notFound }
        guard !isUsed, now < expires else { return .expired }
        switch request.method {
        case "GET":
            return .form
        case "POST":
            do {
                let address = try AddonAddress(pasted: request.formField("link") ?? "")
                isUsed = true
                return .received(address)
            } catch {
                return .badLink(error as? AddonAddress.Problem ?? .notALink)
            }
        default:
            return .notFound
        }
    }
}
