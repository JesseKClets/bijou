/// Keeps a film at its spot when the user leaves the app and comes back.
/// On an Apple TV, Apple's player can start at the beginning then, although it shows the right picture.
public struct ReturnSpot: Sendable, Equatable {
    /// In seconds.
    public let position: Double
    /// The film goes on from the right spot, or the user chose another one.
    public private(set) var isDone = false
    /// The film was at the right spot since the return.
    public private(set) var wasThere = false
    private var corrections = 0
    private var checksElsewhere = 0

    /// Nobody chooses a spot this close to the beginning while paused, as far as we can tell: it is the bug.
    static let beginning: Double = 5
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
        // A return can begin a few seconds early, where the video can be cut.
        if now > position - 15, now < position + 3 {
            wasThere = true
            checksElsewhere = 0
            return nil
        }
        let isLost = !wasThere || now < Self.beginning
        if isPlaying {
            guard isLost, corrections < Self.maxCorrections else {
                isDone = true
                return nil
            }
            checksElsewhere = 0
            corrections += 1
            return position
        }
        // The engine can report the right spot before Apple's player is there, so the beginning is never a choice.
        checksElsewhere = isLost ? 0 : checksElsewhere + 1
        isDone = checksElsewhere >= Self.checksForChoice
        return nil
    }

    /// The spot to keep when the user leaves again before this is done.
    public func next(leavingAt now: Double) -> Double { wasThere && now >= Self.beginning ? now : position }
}
