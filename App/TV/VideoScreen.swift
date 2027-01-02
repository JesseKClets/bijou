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
    /// Where to look for subtitles.
    var addons: [AddonAddress] = []
    /// A few words about the version, if it is not what the user asked for.
    var note: String?
    /// Bijou picked this one, so it goes on to the next if it does not play.
    var isPick = false
    /// Other languages that are fine for this one.
    var accepts: Set<Language> = []
}

/// Plays one video on the whole screen: in Apple's player, or in our own view if Apple's cannot show the picture.
struct VideoScreen: View {
    let video: Video
    /// Whether the real video plays, and its language if the user wants another one. Called once.
    var onResult: (Bool, Language?) -> Void = { _, _ in }
    @State private var hasResult = false
    @StateObject private var player = Player(screen: .system)
    @State private var showsSound = false
    @State private var shownSound: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(WatchStore.self) private var watched
    @Environment(TrackStore.self) private var memory
    @Environment(PickStore.self) private var picks

    var body: some View {
        ZStack {
            Color.black
            if video.isPick, !hasResult, player.status == .failed {
                ProgressView()
            } else if player.status == .failed {
                ContentUnavailableView {
                    Label("Can't play this stream", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("Try another one.")
                } actions: {
                    Button("Back") { dismiss() }
                }
            } else if player.drawsOwnPicture {
                OwnPicture(player: player, video: video)
            } else {
                SystemPlayer(player: player, video: video)
                if player.systemPlayer == nil { ProgressView() }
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
        .ignoresSafeArea()
        .task {
            let start = video.playable.flatMap(watched.history.position)
            await player.play(
                video.url, headers: video.headers, name: video.name, from: start,
                choice: video.playable.map { memory.choice(for: $0.title.id) } ?? .init())
        }
        .task {
            guard let playable = video.playable else { return }
            let files = await Fetch.subtitles(playable, from: video.addons)
            guard !Task.isCancelled, !files.isEmpty else { return }
            let languages = Locale.preferredLanguages.compactMap { Language($0) }
            player.add(SubtitleGroup.groups(files, for: video.version, preferring: languages))
        }
        .task { await watchStart() }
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
            dismiss()
        }
        .onDisappear {
            if player.status != .ended { remember() }
            player.stop()
        }
        .saysReady("player", showsSound)
    }

    /// Not while a picked version can still turn out to be the wrong one.
    private var isShown: Bool { player.status == .playing && (hasResult || !video.isPick) }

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
        let other = picks.picker(for: playable).otherLanguage(in: player.tracks.sounds)
        let isFine = other.map { video.accepts.contains($0) || player.choice.audio == $0 } ?? true
        finish(isFine || !video.isPick, other)
    }

    private func finish(_ plays: Bool, _ other: Language? = nil) {
        if plays || !video.isPick { hasResult = true } else { player.stop() }
        onResult(plays, other)
    }

    private func remember(ended: Bool = false) {
        guard let playable = video.playable, ended || !player.isReturning else { return }
        watched.record(playable, position: ended ? player.duration : player.position, duration: player.duration)
    }
}

/// Apple's player screen. It also starts the sound, see "Who owns the audio session" in the engine's guide.
private struct SystemPlayer: UIViewControllerRepresentable {
    let player: Player
    let video: Video

    @MainActor final class Coordinator { var links: Set<AnyCancellable> = [] }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        // The engine switches the TV to the right frame rate and HDR itself.
        controller.appliesPreferredDisplayCriteriaAutomatically = false
        controller.allowsPictureInPicturePlayback = false
        // Directly, and not through a SwiftUI update, so it is there before the engine starts to play.
        player.$systemPlayer.sink { [weak controller] in controller?.player = $0 }
            .store(in: &context.coordinator.links)
        player.$tracks.removeDuplicates()
            .sink { [weak controller, weak player] tracks in
                guard let player else { return }
                controller?.transportBarCustomMenuItems = TrackMenus.items(tracks, player: player)
            }
            .store(in: &context.coordinator.links)
        addSubtitles(to: controller)
        if !video.about.isEmpty {
            let version = UIHostingController(rootView: VersionInfo(player: player, video: video))
            version.title = "Version"
            version.view.backgroundColor = .clear
            version.preferredContentSize = CGSize(width: 0, height: 320)
            controller.customInfoViewControllers = [version]
        }
        return controller
    }

    /// Between the picture and the buttons.
    private func addSubtitles(to controller: AVPlayerViewController) {
        guard let space = controller.contentOverlayView else { return }
        let subtitles = UIHostingController(rootView: SubtitleView(player: player))
        subtitles.view.backgroundColor = .clear
        subtitles.view.isUserInteractionEnabled = false
        subtitles.view.frame = space.bounds
        subtitles.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        controller.addChild(subtitles)
        space.addSubview(subtitles.view)
        subtitles.didMove(toParent: controller)
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {}

    static func dismantleUIViewController(_ controller: AVPlayerViewController, coordinator: Coordinator) {
        coordinator.links = []
        controller.player = nil
    }
}

/// Which version this is, in the panel under the bar of Apple's player. Never the link.
private struct VersionInfo: View {
    @ObservedObject var player: Player
    let video: Video

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Self.lines(video, player.tracks), id: \.self) { Text($0).lineLimit(3) }
        }
        .font(.caption)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }

    static func lines(_ video: Video, _ tracks: Tracks) -> [String] {
        var lines: [String] = []
        for line in video.about.flatMap({ $0.split(whereSeparator: \.isNewline) }).map(String.init)
        where !lines.contains(line) { lines.append(line) }
        let sounds = MediaTrack.named(tracks.sounds).map(\.name)
        return lines + (sounds.isEmpty ? [] : ["Audio: " + sounds.joined(separator: " · ")])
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
            .overlay { SubtitleView(player: player, isRaised: showsControls || player.status == .paused) }
            .overlay(alignment: .bottom) {
                if showsControls || player.status == .paused { controls }
            }
            .focusable()
            .focused($isFocused)
            .onAppear {
                isFocused = true
            }
            // No screen saver during a film, but a paused one may get it.
            .onChange(of: player.status, initial: true) { _, status in
                UIApplication.shared.isIdleTimerDisabled = status != .paused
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
                TrackList(player: player, about: VersionInfo.lines(video, player.tracks))
            }
            #if DEBUG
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
