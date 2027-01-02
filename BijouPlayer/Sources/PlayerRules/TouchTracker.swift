import Foundation

/// Tells a turn around the ring of the Siri Remote from a swipe. Positions go from -1 to 1, and the middle is 0, 0.
public struct TouchTracker: Sendable {
    public enum Event: Sendable, Equatable {
        /// Nothing to do, or not clear yet.
        case nothing
        /// Around the ring, in radians. Clockwise is above zero.
        case turned(Double)
        /// To the side, as a part of the width of the pad, and how many widths per second.
        case swiped(Double, speed: Double)
        /// Up or down. The system moves the focus then.
        case movedAway
        /// The finger left. The speed is in widths per second, and zero if it was not a swipe.
        case lifted(speed: Double)
    }

    private enum Kind { case unclear, turn, swipe, other }
    private struct Point { let x, y, time: Double }

    /// The ring begins here. A little less to leave it, so a finger on the border does not flicker.
    static let ring = 0.55
    static let middle = 0.45
    /// This much around the ring is a turn, in radians.
    static let turn = 0.3
    /// This much in a straight line is a swipe.
    static let swipe = 0.25

    private var kind = Kind.unclear
    private var start: Point?
    private var last: Point?
    private var angle: Double?
    private var isInRing = false
    private var arc = 0.0
    private var speed = 0.0
    private var turned: Double?

    public init() {}

    /// A press on the ring is not meant as one while the finger goes around it.
    public func isTurning(at time: Double) -> Bool { kind == .turn && turned.map { time - $0 < 0.25 } ?? false }
    /// Probably a turn, so the focus should not move.
    public var mayTurn: Bool { kind == .turn || (kind == .unclear && isInRing && abs(arc) > Self.turn / 3) }
    public var isTouched: Bool { start != nil }
    /// Where the finger is on the ring, for the small icon. Zero is at the top, and clockwise is above zero.
    public var place: Double? { angle.map { .pi / 2 - $0 } }

    public mutating func move(x: Double, y: Double, at time: Double) -> Event {
        guard x.isFinite, y.isFinite else { return .nothing }
        // The remote says exactly this when the finger leaves.
        if x == 0, y == 0 { return lift(at: time) }
        let point = Point(x: x, y: y, time: time)
        let radius = (x * x + y * y).squareRoot()
        defer { last = point }
        guard let start, let last else {
            start = point
            isInRing = radius >= Self.ring
            angle = isInRing ? atan2(y, x) : nil
            return .nothing
        }
        switch kind {
        case .unclear:
            if radius < Self.middle { isInRing = false }
            if isInRing {
                arc += step(to: point, radius)
                // Straight to the edge.
                let out = abs(radius - (start.x * start.x + start.y * start.y).squareRoot())
                if out >= Self.swipe, abs(x - start.x) > abs(y - start.y) * 1.5, abs(arc) < Self.turn {
                    kind = .swipe
                    return .swiped(0, speed: 0)
                }
                guard abs(arc) >= Self.turn else { return .nothing }
                kind = .turn
                turned = time
                // What it took to be sure does not count, so nothing jumps.
                return .turned(0)
            }
            angle = nil
            let (dx, dy) = (abs(x - start.x), abs(y - start.y))
            if dx >= Self.swipe, dx > dy * 1.5 {
                kind = .swipe
                return .swiped(0, speed: 0)
            }
            guard dy >= Self.swipe || dx >= Self.swipe * 2 else { return .nothing }
            kind = .other
            return .movedAway
        case .turn:
            let step = step(to: point, radius)
            if abs(step) > 0.01 { turned = time }
            return .turned(step)
        case .swipe:
            let part = (x - last.x) / 2
            let seconds = time - last.time
            if seconds > 0 { speed = speed * 0.6 + part / seconds * 0.4 }
            return .swiped(part, speed: abs(speed))
        case .other: return .nothing
        }
    }

    /// Clockwise since the last position on the ring. Nothing through the middle, where an angle says little.
    private mutating func step(to point: Point, _ radius: Double) -> Double {
        guard radius >= Self.middle else {
            angle = nil
            return 0
        }
        let new = atan2(point.y, point.x)
        defer { angle = new }
        guard let angle else { return 0 }
        var step = angle - new
        if step > .pi { step -= 2 * .pi } else if step < -.pi { step += 2 * .pi }
        // No finger goes this far between two positions.
        return abs(step) < 1.2 ? step : 0
    }

    private mutating func lift(at time: Double) -> Event {
        guard let last else { return .nothing }
        // A finger that rested before it left does not glide.
        let rested = time - last.time > 0.1
        let event = Event.lifted(speed: kind == .swipe && !rested ? speed : 0)
        self = Self()
        return event
    }
}
