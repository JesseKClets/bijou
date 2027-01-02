/// Works out the speed of a connection from how many bytes came in.
public struct SpeedMeter: Sendable {
    /// Over how many seconds to look. A shorter peak says little.
    private let span: Double
    private var samples: [(time: Double, bytes: Double)] = []
    /// The best so far, in bits per second. A video that has enough stops loading, so an average would be too low.
    public private(set) var speed: Double?

    public init(span: Double) { self.span = span }

    /// - Parameter bytes: Everything since the start.
    public mutating func add(bytes: Int64, at time: Double) {
        let bytes = Double(bytes)
        if let last = samples.last, bytes < last.bytes || time <= last.time { samples = [] }
        samples.append((time, bytes))
        guard let first = samples.lastIndex(where: { time - $0.time >= span }) else { return }
        samples.removeFirst(first)
        let found = (bytes - samples[0].bytes) * 8 / (time - samples[0].time)
        if found > 0 { speed = max(speed ?? 0, found) }
    }

    /// What to save after watching. Playing shows that the connection reaches at least this speed.
    /// Only if the video had to wait, it was not faster than this either.
    public static func toSave(old: Double?, measured: Double?, hadToWait: Bool) -> Double? {
        guard let measured else { return old }
        guard let old, !hadToWait else { return measured }
        return max(old, measured)
    }
}

/// Notices that a video keeps stopping to load.
public struct WaitCounter: Sendable {
    static let limit = 3
    static let window: Double = 300
    /// Loading right after the start or a jump is normal.
    static let grace: Double = 10

    private var waits: [Double] = []
    /// At least once, apart from after the start or a jump.
    public private(set) var hadToWait = false
    private var jumped: Double?

    public init() {}

    public mutating func jump(at time: Double) { jumped = time }

    /// - Returns: Whether it is time to offer a smaller version.
    public mutating func wait(at time: Double) -> Bool {
        if let jumped, time - jumped < Self.grace { return false }
        hadToWait = true
        waits = waits.filter { time - $0 < Self.window } + [time]
        guard waits.count >= Self.limit else { return false }
        waits = []
        return true
    }
}
