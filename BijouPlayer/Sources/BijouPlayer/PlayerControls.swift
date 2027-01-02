import AetherEngine
import Combine
import PlayerRules
import UIKit

/// A button over the film, only when it is needed.
public struct PlayerOffer: Identifiable {
    public let id: String
    public let title: String
    public let run: @MainActor () -> Void

    public init(id: String, title: String, run: @escaping @MainActor () -> Void) {
        self.id = id
        self.title = title
        self.run = run
    }
}

/// Connects the remote, the rules and the engine.
@MainActor
final class PlayerControls: ObservableObject {
    @Published private(set) var mode = Controls.Mode.hidden
    @Published private(set) var isPaused = false
    @Published private(set) var scrub: Scrub?
    /// Where the finger is on the ring, only while it turns.
    @Published private(set) var ring: Double?
    @Published private(set) var offers: [PlayerOffer] = []
    @Published private(set) var isMenuOpen = false
    /// The bar has the focus, and no button.
    @Published var isOnBar = true

    var title = ""
    var subtitle: String?
    let player: Player
    let previews: Previews
    var onExit: () -> Void = {}
    var onCloseOffers: () -> Void = {}

    private var rules = Controls() {
        didSet {
            guard rules.mode != mode else { return }
            if mode == .hidden { shownSince = Self.now }
            mode = rules.mode
        }
    }
    private var tracker = TouchTracker()
    private var filter = PressFilter()
    private let pad = RemotePad()
    private var wasPlaying = false
    /// There is a film, as far as the engine knows.
    private var hasFilm = false
    /// The app shows it, and not something else on top.
    private var isShown = true
    /// This swipe did its work already, by showing the controls.
    private var isSwipeSpent = false
    private var shownSince = 0.0
    private var gliding: Task<Void, Never>?
    private var ticking: Task<Void, Never>?
    private var watching: Set<AnyCancellable> = []

    private static var now: Double { ProcessInfo.processInfo.systemUptime }

    init(_ player: Player) {
        self.player = player
        previews = Previews(player.engine)
        pad.onMove = { [weak self] in self?.move(x: $0, y: $1, at: $2) }
        player.engine.$playbackPhase.removeDuplicates().sink { [weak self] in self?.follow($0) }.store(in: &watching)
        player.engine.nowPlayingCommandInterceptor = { [weak self] in self?.hear($0) ?? false }
        NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)
            .sink { [weak self] _ in self?.leaveScrub(playing: false) }
            .store(in: &watching)
    }

    func start() {
        pad.start()
        guard ticking == nil else { return }
        ticking = Task { [weak self] in
            while !Task.isCancelled {
                self?.rules.tick(at: Self.now)
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    func stop() {
        pad.stop()
        ticking?.cancel()
        ticking = nil
        gliding?.cancel()
        previews.close()
    }

    /// What the bar shows. A jump counts at once.
    var position: Double { scrub?.target ?? player.target ?? player.position }

    /// Whether the focus may go to another button now.
    var maySwitchButton: Bool {
        switch mode {
        case .details: true
        // The same press or swipe that showed the controls does not move the focus too.
        case .shown: !tracker.mayTurn && Self.now - shownSince > 0.25
        case .hidden: offers.count > 1 && !tracker.mayTurn
        case .scrubbing: false
        }
    }

    // MARK: The film

    private func follow(_ phase: PlaybackPhase) {
        switch phase {
        case .playing, .rebuffering, .stalled:
            hasFilm = true
            rules.isReady = isShown
            rules.play(true, at: Self.now)
        case .paused:
            hasFilm = true
            rules.isReady = isShown
            rules.play(false, at: Self.now)
        case .error, .loading:
            hasFilm = false
            rules.isReady = false
            leaveScrub(playing: false)
        case .ended:
            hasFilm = false
            leaveScrub(playing: false)
            rules.end()
        case .idle, .seeking: break
        }
        let paused = rules.isReady && !rules.isPlaying
        if paused != isPaused { isPaused = paused }
    }

    /// - Returns: Whether the engine should leave it alone.
    private func hear(_ command: NowPlayingRemoteCommand) -> Bool {
        switch command {
        case .play, .pause, .togglePlayPause:
            guard rules.isReady else { return false }
            guard filter.accepts(.system, at: Self.now) else { return true }
            guard scrub != nil else { return false }
            // It waits already, so only playing means something.
            if command != .pause { run(rules.press(.playPause, at: Self.now)) }
            return true
        case .skip, .changePosition:
            leaveScrub(playing: wasPlaying)
            player.forgetJump()
            rules.touch(at: Self.now)
            return false
        default: return false
        }
    }

    // MARK: Buttons

    func press(_ button: Controls.Button) {
        let now = Self.now
        // The finger goes around the ring, and pressed it a little.
        if [.left, .right, .up, .down].contains(button), tracker.isTurning(at: now) { return }
        if button == .playPause, !filter.accepts(.button, at: now) { return }
        run(rules.press(button, at: now))
    }

    private func run(_ action: Controls.Action) {
        switch action {
        case .nothing: break
        case .togglePlay: player.togglePlayPause()
        case .skip(let seconds): player.skip(seconds)
        case .nudge(let seconds): change { $0.jump(by: seconds) }
        case .playFromHere:
            guard let target = scrub?.target else { return }
            endScrub()
            player.play(from: target)
        case .cancelScrub:
            endScrub()
            if wasPlaying { player.resume() }
        case .closeOffers: onCloseOffers()
        case .exit: onExit()
        }
    }

    func show(_ isShown: Bool) {
        guard isShown != self.isShown else { return }
        self.isShown = isShown
        rules.isReady = hasFilm && isShown
    }

    func use() { rules.touch(at: Self.now) }

    func set(_ new: [PlayerOffer]) {
        rules.hasOffers = !new.isEmpty
        if new.map(\.id) != offers.map(\.id) { offers = new }
    }

    func menu(isOpen: Bool) {
        rules.isMenuOpen = isOpen
        rules.touch(at: Self.now)
        isMenuOpen = isOpen
    }

    func openDetails() { rules.openDetails(at: Self.now) }

    func startOver() {
        rules.closeDetails(at: Self.now)
        player.play(from: 0)
    }

    // MARK: Looking for a spot

    func move(x: Double, y: Double, at time: Double) {
        switch tracker.move(x: x, y: y, at: time) {
        case .nothing: break
        case .movedAway: rules.touch(at: time)
        case .turned(let angle):
            guard scrub != nil || begin(byTurning: true, at: time) else { return }
            change { $0.turn(by: angle) }
            ring = tracker.place
        case .swiped(let part, let speed):
            guard !isSwipeSpent else { return }
            guard scrub != nil || begin(byTurning: false, at: time) else { return isSwipeSpent = true }
            change { $0.swipe(by: part, speed: speed) }
        case .lifted(let speed):
            ring = nil
            defer { isSwipeSpent = false }
            guard !isSwipeSpent, speed != 0, scrub != nil else { return }
            change { $0.release(speed: speed) }
            glide()
        }
    }

    private func begin(byTurning: Bool, at time: Double) -> Bool {
        // Over the buttons a finger moves the focus.
        guard isOnBar || mode == .hidden, let new = Scrub(from: position, duration: player.duration),
            rules.scrub(byTurning: byTurning, at: time)
        else { return false }
        wasPlaying = rules.isPlaying || player.playsAfterJump
        scrub = new
        player.pause()
        return true
    }

    private func change(_ edit: (inout Scrub) -> Void) {
        guard var new = scrub else { return }
        edit(&new)
        guard new != scrub else { return }
        scrub = new
        previews.show(new.target, mayRead: !player.hadToWait && !player.isWaiting)
    }

    private func glide() {
        gliding?.cancel()
        gliding = Task { [weak self] in
            var last = Self.now
            while !Task.isCancelled, self?.scrub?.isGliding == true {
                try? await Task.sleep(for: .milliseconds(16))
                guard !Task.isCancelled else { return }
                let now = Self.now
                self?.change { $0.glide(for: now - last) }
                last = now
            }
        }
    }

    private func endScrub() {
        gliding?.cancel()
        scrub = nil
        ring = nil
        previews.close()
    }

    private func leaveScrub(playing: Bool) {
        guard scrub != nil else { return }
        endScrub()
        rules.leaveScrub(at: Self.now)
        if playing { player.resume() }
    }
}
