/// What the player shows on top of the film, and what each button does then.
public struct Controls: Sendable, Equatable {
    public enum Mode: Sendable, Equatable { case hidden, shown, scrubbing, details }
    public enum Button: Sendable { case select, playPause, back, left, right, up, down }
    public enum Action: Sendable, Equatable {
        case nothing, togglePlay
        case skip(Double)
        /// While looking for a spot.
        case nudge(Double)
        case playFromHere, cancelScrub, closeOffers, focusBar, exit
    }

    /// In seconds.
    static let patience = 4.0
    static let step = 10.0

    public private(set) var mode = Mode.hidden
    /// The film is there. Before that, only Back works.
    public var isReady = false
    public private(set) var isPlaying = false
    public var isMenuOpen = false
    public var hasOffers = false
    private var used = 0.0

    public init() {}

    /// A paused film always shows them, also when the iPhone paused it.
    public mutating func play(_ plays: Bool, at time: Double) {
        guard plays != isPlaying else { return }
        isPlaying = plays
        used = time
        if !plays, isReady, mode == .hidden { mode = .shown }
    }

    /// The film is over. Whatever was open makes room for the offers, such as the next episode.
    public mutating func end() {
        isReady = false
        isPlaying = false
        mode = .hidden
    }

    /// - Parameter onBar: Nothing else has the focus, such as a button.
    public mutating func press(_ button: Button, onBar: Bool = true, at time: Double) -> Action {
        guard isReady else { return button == .back ? .exit : .nothing }
        used = time
        switch (button, mode) {
        case (.back, .scrubbing):
            mode = .shown
            return .cancelScrub
        case (.back, .details):
            mode = .shown
            return .nothing
        case (.back, _):
            if hasOffers { return .closeOffers }
            // While paused they stay, so there is nothing to hide.
            guard mode == .shown, isPlaying else { return onBar ? .exit : .focusBar }
            mode = .hidden
            return .nothing
        case (.select, .scrubbing), (.playPause, .scrubbing):
            mode = .shown
            return .playFromHere
        case (.left, .scrubbing): return .nudge(-Self.step)
        case (.right, .scrubbing): return .nudge(Self.step)
        case (.playPause, .details): return .togglePlay
        case (.up, .scrubbing), (.down, .scrubbing), (_, .details): return .nothing
        case (.select, _), (.playPause, _):
            mode = .shown
            return .togglePlay
        case (.left, _), (.right, _):
            mode = .shown
            return .skip(button == .left ? -Self.step : Self.step)
        case (.up, _), (.down, _):
            mode = .shown
            return .nothing
        }
    }

    /// The finger moved, or the focus.
    public mutating func touch(at time: Double) {
        guard isReady else { return }
        used = time
        if mode == .hidden { mode = .shown }
    }

    /// - Returns: Whether it may begin. A swipe over a playing film only shows the controls, because that happens by
    ///   accident. Nobody turns around the ring by accident.
    public mutating func scrub(byTurning: Bool, at time: Double) -> Bool {
        guard isReady, !isMenuOpen, mode == .shown || mode == .hidden else { return false }
        used = time
        guard byTurning || mode == .shown else {
            mode = .shown
            return false
        }
        mode = .scrubbing
        return true
    }

    /// Something else moved the film, such as the iPhone.
    public mutating func leaveScrub(at time: Double) {
        guard mode == .scrubbing else { return }
        used = time
        mode = .shown
    }

    public mutating func openDetails(at time: Double) {
        guard isReady, mode == .shown else { return }
        used = time
        mode = .details
    }

    public mutating func closeDetails(at time: Double) {
        guard mode == .details else { return }
        used = time
        mode = .shown
    }

    /// Hides them after a while. Call this a few times per second.
    public mutating func tick(at time: Double) {
        // A paused film keeps them, and so does a menu, which would close with them.
        if !isPlaying || isMenuOpen { used = time }
        if mode == .shown, time - used >= Self.patience { mode = .hidden }
    }
}

/// The remote's own play button can arrive twice: as a button, and as a command from the system.
public struct PressFilter: Sendable {
    public enum Source: Sendable { case button, system }
    private var last: (source: Source, time: Double)?

    public init() {}

    /// Whether this one counts.
    public mutating func accepts(_ source: Source, at time: Double) -> Bool {
        if let last, last.source != source, abs(time - last.time) < 0.4 { return false }
        last = (source, time)
        return true
    }
}
