/// Moves subtitles in time, for a file that does not fit the video exactly.
public struct SubtitleShift: Sendable, Equatable {
    public static let none = Self(halves: 0)
    /// The most in one direction, in seconds.
    public static let limit = 30

    /// In half seconds, so many small steps always come back to exactly zero.
    private let halves: Int

    private init(halves: Int) { self.halves = min(max(halves, -2 * Self.limit), 2 * Self.limit) }

    /// Above zero is later.
    public var seconds: Double { Double(halves) / 2 }
    public var later: Self { Self(halves: halves + 1) }
    public var earlier: Self { Self(halves: halves - 1) }

    /// Such as "1.5 s later", or nothing.
    public var name: String? {
        guard halves != 0 else { return nil }
        let size = abs(halves)
        return "\(size / 2)\(size % 2 == 0 ? "" : ".5") s \(halves > 0 ? "later" : "earlier")"
    }
}
