import AVKit
import BijouCore
import Combine
import SwiftUI

struct Video: Identifiable {
    let id = UUID()
    let name: String
    /// Can hold a key. Never show or log it.
    let url: URL
    var headers: [String: String] = [:]
    /// To remember where the user stopped. Nothing for the sound test.
    var playable: Playable?
    /// What the stream is called, to find subtitles that fit.
    var version = ""
    /// What the add-on says about it, as in the list of versions.
    var about: [String] = []
    /// In bytes, if the add-on says it.
    var size: Double?
    /// Where to look for subtitles.
    var addons: [AddonAddress] = []
    /// Where to look for what the film is about.
    var catalogs: [AddonAddress] = []
    /// A few words about the version, if it is not what the user asked for.
    var note: String?
    /// Bijou picked this one, so it goes on to the next if it does not play.
    var isPick = false
    /// Other languages that are fine for this one.
    var accepts: Set<Language> = []
    /// In seconds. Nothing means where the user stopped last time.
    var start: Double?
}

/// Plays one video on the whole screen: in Apple's player, or in our own view if Apple's cannot show the picture.
struct VideoScreen: View {
    let video: Video
    /// Whether the real video plays, and its language if the user wants another one. Called once.
    var onResult: (Bool, Language?) -> Void = { _, _ in }
    /// A clearly smaller version, if there is one.
    var smaller: () -> Pick? = { nil }
    /// The user wants that one, from this spot.
    var onSmaller: (Pick, Double) -> Void = { _, _ in }
    /// The next episode, if there is one.
    var next: Playable?
    var onNext: () -> Void = {}
    /// The credits.
    @State private var isAtEnd = false
    /// Our own view has no button for it, so it asks at the end.
    @State private var asksNext = false
    @State private var hasResult = false
    /// Counts up when the user tries again.
    @State private var attempt = 0
    /// Where it stopped, if it was playing already.
    @State private var failedAt: Double?
    @State private var offer: Pick?
    /// The picture is there. Loading after a jump does not count.
    @State private var hasStarted = false
    @StateObject private var player = Player(screen: .system)
    @State private var showsSound = false
    @State private var shownSound: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(WatchStore.self) private var watched
    @Environment(TrackStore.self) private var memory
    @Environment(PickStore.self) private var picks

    var body: some View {
        picture
            .ignoresSafeArea()
            .task(id: attempt) {
                let start = failedAt ?? video.start ?? video.playable.flatMap(watched.history.position)
                let choice = video.playable.map { memory.choice(for: $0.title.id) } ?? .init()
                await player.play(
                    video.url, headers: video.headers, name: video.name, from: start,
                    choice: choice,
                    speaking: video.playable.map { picks.picker(for: $0).spoken(chosen: choice.audio) } ?? [])
            }
            .task(id: attempt) {
                guard let playable = video.playable, player.tracks.groups.isEmpty else { return }
                let files = await Fetch.subtitles(playable, from: video.addons)
                guard !Task.isCancelled, !files.isEmpty else { return }
                let languages = Locale.preferredLanguages.compactMap { Language($0) }
                player.add(SubtitleGroup.groups(files, for: video.version, preferring: languages))
            }
            .task(id: attempt) { if !hasResult { await watchStart() } }
            .task(id: next == nil) {
                while next != nil, !Task.isCancelled {
                    isAtEnd = WatchHistory.isAtEnd(player.position, of: player.duration)
                    try? await Task.sleep(for: .seconds(1))
                }
            }
            .modifier(NextQuestion(isShown: $asksNext, name: next?.episode, play: onNext) { dismiss() })
            .onChange(of: isRight && (player.status == .playing || player.status == .paused)) { _, shows in
                guard !hasStarted, shows else { return }
                withAnimation(.easeOut(duration: 0.6)) { hasStarted = true }
            }
            .modifier(
                SmallerOffer(player: player, hasResult: hasResult, offer: $offer, find: smaller, play: playSmaller)
            )
            .onChange(of: player.choice) { _, choice in
                if let playable = video.playable { memory.remember(choice, for: playable.title.id) }
            }
            .task {
                // Now and then, in case the Apple TV loses power.
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(15))
                    if !Task.isCancelled { remember() }
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { remember() }
            }
            .task(id: isShown ? player.sound ?? "" : nil) {
                // Once, and not again after every pause.
                guard isShown, (player.sound ?? "") != shownSound else {
                    return withAnimation { showsSound = false }
                }
                shownSound = player.sound ?? ""
                withAnimation { showsSound = player.sound != nil || video.note != nil }
                try? await Task.sleep(for: .seconds(5))
                guard !Task.isCancelled else { return }
                withAnimation { showsSound = false }
            }
            .onChange(of: player.status) { _, status in
                // A clip that ends at once is for `watchStart`, which goes on to the next version.
                guard status == .ended, hasResult || !video.isPick else { return }
                remember(ended: true)
                guard next != nil, player.drawsOwnPicture else { return dismiss() }
                offer = nil
                Task {
                    // Whatever was open needs a moment to close.
                    try? await Task.sleep(for: .milliseconds(600))
                    asksNext = true
                }
            }
            .onDisappear {
                if player.status != .ended { remember() }
                if video.playable != nil { picks.learn(speed: player.speed, hadToWait: player.hadToWait) }
                player.stop()
            }
            .saysReady("player", showsSound)
            .saysReady("error", player.status == .failed && (hasResult || !video.isPick))
    }

    private var picture: some View {
        ZStack {
            Color.black
            if video.isPick, !hasResult, player.status == .failed {
                Color.black
            } else if player.status == .failed {
                ContentUnavailableView {
                    Label("Can't play this version", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("Check your internet connection and try again, or go back and choose another version.")
                } actions: {
                    Button("Try Again", action: tryAgain)
                    Button("Back") { dismiss() }
                }
            } else if player.drawsOwnPicture {
                OwnPicture(player: player, video: video)
            } else {
                SystemPlayer(player: player, video: video, actions: actions)
            }
            if !hasStarted, player.status != .failed || (video.isPick && !hasResult) {
                StartView(name: video.name, picture: video.playable?.picture)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .topTrailing) {
            if showsSound {
                VStack(alignment: .trailing, spacing: 4) {
                    if let sound = player.sound { Text(sound) }
                    if let note = video.note { Text(note).foregroundStyle(.secondary) }
                }
                .font(.caption)
                .padding(.horizontal, 20).padding(.vertical, 10)
                .background(.regularMaterial, in: .rect(cornerRadius: 24))
                .padding(60)
                .transition(.opacity)
                .allowsHitTesting(false)
            }
        }
    }

    /// Not while a picked version can still turn out to be the wrong one.
    private var isRight: Bool { hasResult || !video.isPick }
    private var isShown: Bool { player.status == .playing && isRight }

    /// Waits until it is clear whether the real video plays.
    private func watchStart() async {
        guard let playable = video.playable else { return }
        let length = playable.length ?? watched.history.entries.first { $0.id == playable.id }?.duration
        let step = 0.2
        var loading = 0.0
        var playing = 0.0
        while !Task.isCancelled {
            switch player.status {
            case .failed: return finish(false)
            case .loading:
                // Not while the user is in another app.
                if scenePhase == .active { loading += step }
                if video.isPick, loading > 30 { return finish(false) }
            case .playing, .paused, .ended:
                if player.duration > 0 {
                    if Tries.isWaitingClip(player.duration, length: length) { return finish(false) }
                    return finishSpoken(in: playable)
                }
                if player.status == .ended { return finish(false) }
                // Some servers never say how long it is.
                playing += step
                if playing > 5 { return finishSpoken(in: playable) }
            }
            try? await Task.sleep(for: .seconds(step))
        }
    }

    /// It plays, but a version that Bijou picked must also speak the right language.
    private func finishSpoken(in playable: Playable) {
        let accepted = video.accepts.union([player.choice.audio].compactMap { $0 })
        let other = picks.picker(for: playable).otherLanguage(in: player.tracks.sounds, accepting: accepted)
        let isFine = other.map(accepted.contains) ?? true
        finish(isFine || !video.isPick, other)
    }

    private func finish(_ plays: Bool, _ other: Language? = nil) {
        if plays || !video.isPick { hasResult = true } else { player.stop() }
        onResult(plays, other)
    }

    /// Shown by Apple's player, at the bottom of the picture.
    private var actions: [PlayerAction] {
        var actions: [PlayerAction] = []
        if offer != nil { actions.append(PlayerAction(title: "Play a Smaller Version") { playSmaller() }) }
        if isAtEnd, next != nil { actions.append(PlayerAction(title: "Next Episode") { onNext() }) }
        return actions
    }

    private func tryAgain() {
        if player.position > 0 { failedAt = player.position }
        // A picked one that played before stays the one to watch.
        if !video.isPick { hasResult = false }
        hasStarted = false
        player.startAgain()
        attempt += 1
    }

    private func playSmaller() {
        // The alert can empty the offer before this runs.
        guard let pick = offer ?? smaller() else { return }
        offer = nil
        let spot = player.position
        remember()
        picks.learn(speed: player.speed, hadToWait: true)
        player.stop()
        onSmaller(pick, spot)
    }

    private func remember(ended: Bool = false) {
        guard let playable = video.playable, ended || !player.isReturning else { return }
        watched.record(playable, position: ended ? player.duration : player.position, duration: player.duration)
    }
}

/// Offers a smaller version when the video keeps stopping to load. Apple's player has its own button for it.
private struct SmallerOffer: ViewModifier {
    @ObservedObject var player: Player
    let hasResult: Bool
    @Binding var offer: Pick?
    let find: () -> Pick?
    let play: () -> Void
    @Environment(PickStore.self) private var picks

    private var isAsking: Binding<Bool> {
        Binding {
            offer != nil && player.drawsOwnPicture
        } set: {
            if !$0 { offer = nil }
        }
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: player.keepsWaiting) { _, keepsWaiting in
                guard keepsWaiting else { return }
                picks.learn(speed: player.speed, hadToWait: true)
                offer = find()
            }
            .alert("This keeps stopping to load", isPresented: isAsking) {
                Button("Play a Smaller Version", action: play)
                Button("Keep Watching", role: .cancel) {}
            }
            .task(id: offer == nil) {
                // Apple's button has no way to say no, so it goes away by itself.
                guard offer != nil, !player.drawsOwnPicture else { return }
                try? await Task.sleep(for: .seconds(20))
                if !Task.isCancelled { offer = nil }
            }
            .saysReady("offer", offer != nil)
            #if DEBUG
                // `-waits YES` at launch acts as if the video keeps stopping, for the simulator check.
                .task(id: hasResult) {
                    if hasResult, UserDefaults.standard.bool(forKey: "waits") { offer = find() }
                }
            #endif
    }
}

/// Asks at the end of an episode, in our own view.
private struct NextQuestion: ViewModifier {
    @Binding var isShown: Bool
    let name: String?
    let play: () -> Void
    let close: () -> Void

    func body(content: Content) -> some View {
        content
            .alert(name ?? "", isPresented: $isShown) {
                Button("Next Episode", action: play)
                Button("Done", role: .cancel, action: close)
            }
            .saysReady("next", isShown)
    }
}

/// A button that Apple's player shows over the picture.
private struct PlayerAction {
    let title: String
    let run: @MainActor () -> Void
}

/// Apple's player screen. It also starts the sound, see "Who owns the audio session" in the engine's guide.
private struct SystemPlayer: UIViewControllerRepresentable {
    let player: Player
    let video: Video
    let actions: [PlayerAction]

    @MainActor final class Coordinator {
        var links: Set<AnyCancellable> = []
        let panel = Panel()
    }

    /// The panel under Apple's bar.
    @MainActor final class Panel: ObservableObject { @Published var isOpen = false }

    private struct Subtitles: View {
        let player: Player
        @ObservedObject var panel: Panel
        var body: some View { SubtitleView(player: player, covered: panel.isOpen ? 0.55 : 0) }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        // The engine switches the TV to the right frame rate and HDR itself.
        controller.appliesPreferredDisplayCriteriaAutomatically = false
        controller.allowsPictureInPicturePlayback = false
        // Directly, and not through a SwiftUI update, so it is there before the engine starts to play.
        player.$systemPlayer.sink { [weak controller] in controller?.player = $0 }
            .store(in: &context.coordinator.links)
        player.$tracks.removeDuplicates().combineLatest(player.$shift)
            .sink { [weak controller, weak player] tracks, shift in
                guard let player else { return }
                controller?.transportBarCustomMenuItems = TrackMenus.items(tracks, shift: shift, player: player)
            }
            .store(in: &context.coordinator.links)
        let panel = context.coordinator.panel
        addSubtitles(to: controller, above: panel)
        if !video.about.isEmpty {
            let version = UIHostingController(
                rootView: VersionInfo(player: player, video: video)
                    .background(.regularMaterial, in: .rect(cornerRadius: 24))
                    .onAppear { panel.isOpen = true }
                    .onDisappear { panel.isOpen = false })
            version.title = "Version"
            version.view.backgroundColor = .clear
            version.preferredContentSize = CGSize(width: 0, height: 350)
            controller.customInfoViewControllers = [version]
        }
        return controller
    }

    /// Between the picture and the buttons.
    private func addSubtitles(to controller: AVPlayerViewController, above panel: Panel) {
        guard let space = controller.contentOverlayView else { return }
        let subtitles = UIHostingController(rootView: Subtitles(player: player, panel: panel))
        subtitles.view.backgroundColor = .clear
        subtitles.view.isUserInteractionEnabled = false
        subtitles.view.frame = space.bounds
        subtitles.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        controller.addChild(subtitles)
        space.addSubview(subtitles.view)
        subtitles.didMove(toParent: controller)
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        guard controller.contextualActions.map(\.title) != actions.map(\.title) else { return }
        controller.contextualActions = actions.map { action in
            UIAction(title: action.title) { _ in action.run() }
        }
    }

    static func dismantleUIViewController(_ controller: AVPlayerViewController, coordinator: Coordinator) {
        coordinator.links = []
        controller.player = nil
    }
}

/// For formats that Apple's player shows as a black screen. Simple controls: play, pause, and 10 seconds back or on.
private struct OwnPicture: View {
    @ObservedObject var player: Player
    let video: Video
    private var name: String { video.name }
    @State private var touched = Date.now
    @State private var showsControls = true
    @State private var showsTracks = false
    @FocusState private var isFocused: Bool

    var body: some View {
        PlayerSurface(player: player)
            .overlay { SubtitleView(player: player, covered: showsControls || player.status == .paused ? 0.27 : 0) }
            .overlay(alignment: .bottom) {
                if showsControls || player.status == .paused { controls }
            }
            .focusable()
            .focused($isFocused)
            .onAppear {
                isFocused = true
            }
            // No screen saver during a film, but a paused or finished one may get it.
            .onChange(of: player.status, initial: true) { _, status in
                UIApplication.shared.isIdleTimerDisabled = status != .paused && status != .ended
                // The question about the next episode cannot open over it.
                if status == .ended { showsTracks = false }
            }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
            .onTapGesture { toggle() }
            .onPlayPauseCommand { toggle() }
            .onMoveCommand { direction in
                switch direction {
                case .left: skip(-10)
                case .right: skip(10)
                default:
                    touched = .now
                    showsTracks = player.tracks.hasSubtitles || player.tracks.sounds.count > 1 || !video.about.isEmpty
                }
            }
            .sheet(isPresented: $showsTracks) {
                TrackList(player: player, video: video)
            }
            #if DEBUG
                // `-version YES` at launch shows the panel that Apple's player has, for screenshots.
                .overlay(alignment: .top) {
                    if UserDefaults.standard.bool(forKey: "version") {
                        VersionInfo(player: player, video: video).frame(height: 350)
                        .background(.regularMaterial, in: .rect(cornerRadius: 24)).padding(60)
                    }
                }
                // `-tracklist YES` at launch opens the list, for screenshots.
                .onChange(of: player.tracks.groups.isEmpty, initial: true) { _, isEmpty in
                    if !isEmpty, UserDefaults.standard.bool(forKey: "tracklist") { showsTracks = true }
                }
            #endif
            .task(id: touched) {
                showsControls = true
                try? await Task.sleep(for: .seconds(4))
                if !Task.isCancelled { showsControls = false }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(name)
            .accessibilityValue(player.status == .paused ? "Paused" : "Playing")
            .accessibilityAddTraits(.isButton)
            .accessibilityAdjustableAction { skip($0 == .increment ? 10 : -10) }
            .accessibilityAction(named: "Subtitles and Audio") { showsTracks = true }
    }

    private var controls: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            VStack(alignment: .leading, spacing: 16) {
                Label(name, systemImage: player.status == .paused ? "pause.fill" : "play.fill").font(.headline)
                ProgressView(value: progress)
                HStack {
                    Text(time(player.position))
                    Spacer()
                    Text(time(player.duration))
                }
                .font(.caption.monospacedDigit())
            }
            .padding(40)
            .background(.regularMaterial, in: .rect(cornerRadius: 24))
            .padding(60)
        }
    }

    private var progress: Double {
        let part = player.position / player.duration
        return part.isFinite ? min(max(part, 0), 1) : 0
    }

    private func time(_ seconds: Double) -> String {
        Duration.seconds(seconds.isFinite ? max(seconds, 0) : 0).formatted(.time(pattern: .hourMinuteSecond))
    }

    private func toggle() {
        touched = .now
        showsControls = true
        player.togglePlayPause()
    }

    private func skip(_ seconds: Double) {
        touched = .now
        player.skip(seconds)
    }
}
