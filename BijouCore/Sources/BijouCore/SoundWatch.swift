/// Notices that the user picked another sound track in Apple's own menu, which does not tell us.
public struct SoundWatch: Sendable {
    private var current: MediaTrack.ID?

    public init() {}

    /// The track a video starts with. That is not a choice of the user.
    public mutating func start(with track: MediaTrack.ID?) { current = track }

    /// - Parameter track: Nothing while the engine is changing it.
    /// - Returns: Whether this is a new choice.
    public mutating func changed(to track: MediaTrack.ID?) -> Bool {
        guard let track else { return false }
        let before = current
        current = track
        return before != nil && track != before
    }
}
