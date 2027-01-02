import Foundation

/// Looking for a spot in the film, before it plays from there.
public struct Scrub: Sendable, Equatable {
    /// One time around the ring.
    public static let secondsPerTurn = 120.0
    /// After this time a glide has lost most of its speed.
    private static let glide = 0.25

    /// Where the film was.
    public let start: Double
    public let duration: Double
    public private(set) var target: Double
    /// In seconds of film per second.
    private var speed = 0.0

    /// Nothing without a length, because there is nowhere to go then.
    public init?(from start: Double, duration: Double) {
        guard duration.isFinite, duration > 0, start.isFinite else { return nil }
        self.start = min(max(start, 0), duration)
        self.duration = duration
        target = self.start
    }

    /// From 0 to 1.
    public var progress: Double { target / duration }
    public var isGliding: Bool { speed != 0 }

    public mutating func turn(by radians: Double) { jump(by: radians / (2 * .pi) * Self.secondsPerTurn) }

    public mutating func jump(by seconds: Double) {
        speed = 0
        move(by: seconds)
    }

    /// - Parameters:
    ///   - part: Of the width of the pad.
    ///   - speed: In widths per second. Faster goes further.
    public mutating func swipe(by part: Double, speed: Double) {
        self.speed = 0
        move(by: part * duration * Self.gain(speed))
    }

    /// The finger left the pad. Goes on for a moment.
    public mutating func release(speed: Double) {
        guard speed.isFinite, abs(speed) > 0.5 else { return }
        self.speed = speed * duration * Self.gain(abs(speed))
    }

    /// Call this for every frame while it glides.
    public mutating func glide(for seconds: Double) {
        guard speed != 0, seconds > 0 else { return }
        let left = exp(-seconds / Self.glide)
        move(by: speed * Self.glide * (1 - left))
        speed *= left
        if abs(speed) < duration / 2000 || target == 0 || target == duration { speed = 0 }
    }

    /// The part of the film that one width of the pad is worth.
    private static func gain(_ speed: Double) -> Double { min(0.06 + 0.05 * max(speed, 0), 0.35) }

    private mutating func move(by seconds: Double) {
        guard seconds.isFinite else { return }
        target = min(max(target + seconds, 0), duration)
    }
}

/// "1:02:03" or "2:03".
public func clockTime(_ seconds: Double, withHours: Bool = false) -> String {
    let all = seconds.isFinite ? Int(min(max(seconds, 0), 359_999)) : 0
    func two(_ number: Int) -> String { number < 10 ? "0\(number)" : "\(number)" }
    guard all >= 3600 || withHours else { return "\(all / 60):\(two(all % 60))" }
    return "\(all / 3600):\(two(all / 60 % 60)):\(two(all % 60))"
}
