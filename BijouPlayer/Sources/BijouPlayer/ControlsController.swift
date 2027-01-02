import Combine
import PlayerRules
import SwiftUI
import UIKit

/// Where things are, in points from the edges. The picture of an Apple TV is always 1920 by 1080.
enum Place {
    static let side = 80.0
    /// The middle of the bar, from the bottom.
    static let bar = 168.0
    /// The title and the buttons end here.
    static let row = 204.0
    static let version = 44.0
    static let offers = 300.0
    static let offersAlone = 80.0
    static let details = 420.0
}

/// Takes the focus and the presses, and holds the real buttons. What only has to be seen is in `ControlsLook`.
final class ControlsController: UIViewController, UIGestureRecognizerDelegate {
    private let controls: PlayerControls
    private let details: AnyView?
    private let bar = BarView()
    private let subtitles = MenuButton(symbol: "captions.bubble", name: "Subtitles")
    private let audio = MenuButton(symbol: "speaker.wave.2", name: "Audio")
    private let version = UIButton(configuration: .plain())
    private let buttons = UIStackView()
    private let offers = UIStackView()
    private var offersBottom: NSLayoutConstraint?
    private var panel: UIViewController?
    /// On this view, so it comes before the screen around the player, which would close everything.
    private lazy var back = makeBack()
    /// For a moment after a menu nothing has the focus. Without this one, Back goes to the system and leaves the app.
    private lazy var lostBack = makeBack()
    /// Where the focus goes when the system asks.
    private weak var wanted: (any UIFocusEnvironment)?
    private var watching: Set<AnyCancellable> = []

    init(controls: PlayerControls, details: AnyView?) {
        self.controls = controls
        self.details = details
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        let look = UIHostingController(rootView: ControlsLook(controls: controls, previews: controls.previews))
        look.view.backgroundColor = .clear
        look.view.isUserInteractionEnabled = false
        add(look, filling: view)
        layOut()

        view.addGestureRecognizer(back)

        for button in [subtitles, audio] {
            button.onMenu = { [weak self, weak button] isOpen in
                self?.controls.menu(isOpen: isOpen)
                // Back to the button afterwards.
                self?.wanted = button
                // Changes wait until the menu is closed, because a new menu would blink.
                if !isOpen { self?.updateMenus() }
            }
        }
        controls.$mode.removeDuplicates().receive(on: RunLoop.main)
            .sink { [weak self] in self?.show($0) }.store(in: &watching)
        controls.$offers.receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.showOffers() }.store(in: &watching)
        controls.player.$tracks.removeDuplicates().map { _ in }
            .merge(with: controls.player.$shift.removeDuplicates().map { _ in }).receive(on: RunLoop.main)
            .sink { [weak self] in self?.updateMenus() }.store(in: &watching)
        bar.onSkip = { [weak self] in self?.controls.press($0 ? .right : .left) }
        bar.onActivate = { [weak self] in self?.controls.press(.select) }
        bar.readValue = { [weak self] in
            guard let controls = self?.controls else { return nil }
            return "\(controls.isPaused ? "Paused" : "Playing"), \(clockTime(controls.position)) of "
                + clockTime(controls.player.duration)
        }
    }

    private func layOut() {
        var style = UIButton.Configuration.plain()
        style.title = "Version"
        style.buttonSize = .small
        version.configuration = style
        version.addAction(UIAction { [weak self] _ in self?.controls.openDetails() }, for: .primaryActionTriggered)
        version.isHidden = details == nil
        buttons.spacing = 24
        buttons.addArrangedSubview(subtitles)
        buttons.addArrangedSubview(audio)
        offers.axis = .vertical
        offers.alignment = .trailing
        offers.spacing = 20
        for part in [bar, buttons, version, offers] {
            part.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(part)
        }
        let bottom = offers.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -Place.offersAlone)
        offersBottom = bottom
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: Place.side),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -Place.side),
            bar.centerYAnchor.constraint(equalTo: view.bottomAnchor, constant: -Place.bar),
            bar.heightAnchor.constraint(equalToConstant: 40),
            buttons.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -Place.side),
            buttons.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -Place.row),
            version.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: Place.side - 24),
            version.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -Place.version),
            offers.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -Place.side), bottom,
        ])
        for part in [buttons, version] { part.alpha = 0 }
    }

    private func add(_ child: UIViewController, filling space: UIView) {
        addChild(child)
        child.view.frame = space.bounds
        child.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        space.addSubview(child.view)
        child.didMove(toParent: self)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        controls.start()
        view.window?.addGestureRecognizer(lostBack)
        focus(bar)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        leave()
    }

    private func makeBack() -> UITapGestureRecognizer {
        let back = UITapGestureRecognizer(target: self, action: #selector(goBack))
        back.allowedPressTypes = [NSNumber(value: UIPress.PressType.menu.rawValue)]
        back.delegate = self
        return back
    }

    /// Exactly one of the two gets each press. An open menu closes itself.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive press: UIPress) -> Bool {
        guard !controls.isMenuOpen else { return false }
        let isHere = (press.responder as? UIView)?.isDescendant(of: view) ?? false
        return gestureRecognizer === back || !isHere
    }

    /// The window stays when the player is gone, and there Back belongs to the other pages.
    func leave() { lostBack.view?.removeGestureRecognizer(lostBack) }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        controls.stop()
    }

    // MARK: What is there

    private func show(_ mode: Controls.Mode) {
        let isShown = mode == .shown
        offersBottom?.constant = isShown ? -Place.offers : -Place.offersAlone
        UIView.animate(withDuration: 0.25) { [self] in
            buttons.alpha = isShown ? 1 : 0
            version.alpha = isShown ? 1 : 0
            offers.alpha = isShown || mode == .hidden ? 1 : 0
            if !UIAccessibility.isReduceMotionEnabled { view.layoutIfNeeded() }
        }
        if mode == .details { return openPanel() }
        if closePanel() { return focus(version) }
        switch mode {
        case .hidden: focus(offers.arrangedSubviews.first ?? bar)
        case .scrubbing: focus(bar)
        case .shown, .details: break
        }
    }

    private func openPanel() {
        guard panel == nil, let details else { return }
        let panel = UIHostingController(
            rootView: DetailsPanel(details: details) { [weak self] in self?.controls.startOver() })
        panel.view.backgroundColor = .clear
        addChild(panel)
        panel.view.frame = CGRect(
            x: 0, y: view.bounds.height - Place.details, width: view.bounds.width, height: Place.details)
        panel.view.autoresizingMask = [.flexibleWidth, .flexibleTopMargin]
        panel.view.alpha = 0
        view.addSubview(panel.view)
        panel.didMove(toParent: self)
        self.panel = panel
        UIView.animate(withDuration: 0.25) { panel.view.alpha = 1 }
        focus(panel)
        Task { [weak self, weak panel] in
            // SwiftUI only has its button after the first time it draws.
            try? await Task.sleep(for: .milliseconds(100))
            if let panel, panel === self?.panel { self?.focus(panel) }
        }
    }

    private func closePanel() -> Bool {
        guard let panel else { return false }
        self.panel = nil
        panel.willMove(toParent: nil)
        panel.view.removeFromSuperview()
        panel.removeFromParent()
        return true
    }

    private func showOffers() {
        let hadFocus = offers.arrangedSubviews.contains { $0.isFocused }
        offers.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for offer in controls.offers {
            var style = UIButton.Configuration.gray()
            style.title = offer.title
            style.cornerStyle = .capsule
            let button = UIButton(configuration: style)
            button.addAction(UIAction { _ in offer.run() }, for: .primaryActionTriggered)
            offers.addArrangedSubview(button)
        }
        // With the controls on the screen the user is busy with something else.
        if hadFocus || controls.mode == .hidden { focus(offers.arrangedSubviews.first ?? bar) }
    }

    private func updateMenus() {
        guard !controls.isMenuOpen else { return }
        let player = controls.player
        subtitles.menu = TrackMenus.subtitles(player.tracks, shift: player.shift, player: player)
        let sounds = TrackMenus.audio(player.tracks, player: player)
        audio.menu = sounds
        audio.isHidden = sounds == nil
    }

    // MARK: The focus

    private func focus(_ part: (any UIFocusEnvironment)?) {
        wanted = part
        // The system draws the focus around what is there now, so it needs the real size.
        view.layoutIfNeeded()
        setNeedsFocusUpdate()
        updateFocusIfNeeded()
    }

    override var preferredFocusEnvironments: [any UIFocusEnvironment] { [wanted, bar].compactMap { $0 } }

    override func shouldUpdateFocus(in context: UIFocusUpdateContext) -> Bool {
        // No direction means that the app asked for it.
        if context.focusHeading.isEmpty { return true }
        // The bar is under the panel.
        if controls.mode == .details, context.nextFocusedItem === bar { return false }
        return controls.maySwitchButton
    }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)
        let isOnBar = context.nextFocusedItem === bar
        if controls.isOnBar != isOnBar { controls.isOnBar = isOnBar }
        if !context.focusHeading.isEmpty, controls.mode == .shown { controls.use() }
    }

    // MARK: Presses

    @objc private func goBack() { controls.press(.back) }

    /// Nothing if a button with the focus, or the system, should get it.
    private func button(for press: UIPress) -> Controls.Button? {
        let isFree = controls.isOnBar || controls.mode == .hidden
        switch press.type {
        case .playPause: return .playPause
        case .select: return controls.isOnBar ? .select : nil
        case .leftArrow: return isFree ? .left : nil
        case .rightArrow: return isFree ? .right : nil
        // Next to one offer there is nowhere to go, so these show the controls.
        case .upArrow: return isFree && !controls.maySwitchButton || controls.isOnBar ? .up : nil
        case .downArrow: return isFree && !controls.maySwitchButton || controls.isOnBar ? .down : nil
        default: return nil
        }
    }

    private var taken: Set<UIPress.PressType> = [.menu]

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var rest = presses
        for press in presses {
            if let button = button(for: press) {
                taken.insert(press.type)
                rest.remove(press)
                controls.press(button)
            } else if press.type == .menu {
                rest.remove(press)
            }
        }
        if !rest.isEmpty { super.pressesBegan(rest, with: event) }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let rest = release(presses)
        if !rest.isEmpty { super.pressesEnded(rest, with: event) }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let rest = release(presses)
        if !rest.isEmpty { super.pressesCancelled(rest, with: event) }
    }

    /// Whoever got the beginning of a press also gets its end.
    private func release(_ presses: Set<UIPress>) -> Set<UIPress> {
        let rest = presses.filter { !taken.contains($0.type) }
        for press in presses where press.type != .menu { taken.remove(press.type) }
        return rest
    }

    #if DEBUG
        /// Does what a finger would do, for the simulator check.
        func show(_ demo: PlayerDemo) {
            switch demo {
            case .subtitles, .audio:
                controls.use()
                let button = demo == .audio ? audio : subtitles
                if demo == .audio {
                    // The test clips have one sound track each.
                    var tracks = Tracks()
                    tracks.sounds = [
                        MediaTrack(id: 0, language: Language("en"), sound: "Dolby Digital 5.1", isDefault: true),
                        MediaTrack(id: 1, language: Language("nl"), sound: "Stereo"),
                    ]
                    tracks.sound = 0
                    audio.menu = TrackMenus.audio(tracks, player: controls.player)
                    audio.isHidden = false
                }
                focus(button)
                button.performPrimaryAction()
            case .details:
                controls.use()
                controls.openDetails()
            case .controls: controls.use()
            case .scrub:
                let now = ProcessInfo.processInfo.systemUptime
                // A few seconds, because the test clips are short.
                for step in 0...6 {
                    let angle = Double(step) * 0.1
                    controls.move(x: 0.9 * sin(angle), y: 0.9 * cos(angle), at: now + Double(step) * 0.016)
                }
            }
        }
    #endif
}

/// The bar takes the focus. It is always there, so the remote works without anything on the screen.
private final class BarView: UIView {
    var onSkip: (Bool) -> Void = { _ in }
    var onActivate: () -> Void = {}
    var readValue: () -> String? = { nil }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isAccessibilityElement = true
        accessibilityLabel = "Film position"
        accessibilityTraits = .adjustable
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var canBecomeFocused: Bool { true }
    override var accessibilityValue: String? {
        get { readValue() }
        set {}
    }
    override func accessibilityIncrement() { onSkip(true) }
    override func accessibilityDecrement() { onSkip(false) }
    override func accessibilityActivate() -> Bool {
        onActivate()
        return true
    }
}

/// A round button that opens a menu. In UIKit, because a menu of SwiftUI blinks while a film plays.
private final class MenuButton: UIButton {
    var onMenu: (Bool) -> Void = { _ in }

    convenience init(symbol: String, name: String) {
        var style = UIButton.Configuration.gray()
        style.image = UIImage(systemName: symbol)
        style.cornerStyle = .capsule
        self.init(configuration: style)
        accessibilityLabel = name
        showsMenuAsPrimaryAction = true
    }

    override func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction, willDisplayMenuFor configuration: UIContextMenuConfiguration,
        animator: (any UIContextMenuInteractionAnimating)?
    ) {
        super.contextMenuInteraction(interaction, willDisplayMenuFor: configuration, animator: animator)
        onMenu(true)
    }

    override func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction, willEndFor configuration: UIContextMenuConfiguration,
        animator: (any UIContextMenuInteractionAnimating)?
    ) {
        super.contextMenuInteraction(interaction, willEndFor: configuration, animator: animator)
        onMenu(false)
    }
}
