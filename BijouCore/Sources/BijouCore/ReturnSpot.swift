/// Keeps a film at its spot when the user leaves the app and comes back.
/// On an Apple TV, Apple's player can start at the beginning then, although it shows the right picture.
public struct ReturnSpot: Sendable, Equatable {
    /// In seconds.
    public let position: Double
    /// The film goes on from the right spot, or the user chose another one.
    public private(set) var isDone = false
    private var corrections = 0
    private var checksElsewhere = 0

    /// So close to the beginning that it cannot be the right spot.
    public static let beginning: Double = 5
    static let maxCorrections = 3
    /// This many checks in a row, paused somewhere else, is the user's choice.
    static let checksForChoice = 10

    /// Nothing if the film had hardly begun.
    public init?(_ position: Double) {
        guard position.isFinite, position >= 30 else { return nil }
        self.position = position
    }

    /// Call this about ten times a second, once the film is back. Returns where to go, if it is in the wrong place.
    public mutating func check(position now: Double, isPlaying: Bool) -> Double? {
        guard !isDone, now.isFinite else { return nil }
        if isPlaying { checksElsewhere = 0 }
        if isPlaying, now < Self.beginning {
            guard corrections < Self.maxCorrections else {
                isDone = true
                return nil
            }
            corrections += 1
            return position
        }
        let isNear = abs(now - position) < 3
        if isPlaying {
            // A little past the spot, because the jump can come just after the start.
            isDone = !isNear
        } else {
            checksElsewhere = isNear ? 0 : checksElsewhere + 1
            isDone = checksElsewhere >= Self.checksForChoice
        }
        return nil
    }
}
