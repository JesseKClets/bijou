import BijouCore
import BijouPlayer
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

/// Plays one video on the whole screen, and decides what the player cannot know: where to start, what to remember, and
/// what comes next.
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
    /// The user closed the button for the next episode.
    @State private var refusedNext = false
    @State private var hasResult = false
    /// Counts up when the user tries again.
    @State private var attempt = 0
    /// Where it stopped, if it was playing already.
    @State private var failedAt: Double?
    @State private var offer: Pick?
    /// The picture is there. Loading after a jump does not count.
    @State private var hasStarted = false
    @StateObject private var player = Player(for: .film)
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
                var film = film
                film.start = failedAt ?? video.start ?? video.playable.flatMap(watched.history.position)
                film.choice = video.playable.map { memory.choice(for: $0.title.id) } ?? .init()
                film.languages = video.playable.map { picks.picker(for: $0).spoken(chosen: film.choice.audio) } ?? []
                await player.play(film)
            }
            .task(id: attempt) {
                guard let playable = video.playable, player.tracks.files.isEmpty else { return }
                let files = await Fetch.subtitles(playable, from: video.addons)
                guard !Task.isCancelled, !files.isEmpty else { return }
                let languages = Locale.preferredLanguages.compactMap { Language($0) }
                player.add(
                    SubtitleGroup.groups(files, for: video.version, preferring: languages).map { group in
                        SubtitleSources(
                            language: group.language,
                            files: SubtitleFile.named(group.files).map {
                                SubtitleSource(url: $0.item.url, language: $0.item.language, name: $0.name)
                            })
                    })
            }
            .task(id: attempt) { if !hasResult { await watchStart() } }
            .task(id: next == nil) {
                while next != nil, !Task.isCancelled {
                    let isNow = WatchHistory.isAtEnd(player.position, of: player.duration)
                    if isNow != isAtEnd {
                        isAtEnd = isNow
                        refusedNext = false
                    }
                    try? await Task.sleep(for: .seconds(1))
                }
            }
            .onChange(of: isRight && (player.status == .playing || player.status == .paused)) { _, shows in
                guard !hasStarted, shows else { return }
                withAnimation(.easeOut(duration: 0.6)) { hasStarted = true }
            }
            .modifier(SmallerOffer(player: player, hasResult: hasResult, offer: $offer, find: smaller))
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
                offer = nil
                // The last picture stays, with the button for the next episode.
                if !offersNext { dismiss() }
            }
            .onDisappear {
                if player.status != .ended { remember() }
                if video.playable != nil { picks.learn(speed: player.speed, hadToWait: player.hadToWait) }
                player.stop()
            }
            .saysReady("player", showsSound)
            .saysReady("subtitles", player.hasShownSubtitles)
            .saysReady("next", offersNext)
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
            } else {
                playerView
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

    private var playerView: some View {
        let view = PlayerView(
            player: player, video: film, isShown: hasStarted, offers: offers, onCloseOffers: closeOffers,
            onExit: { dismiss() },
            details: video.about.isEmpty ? nil : VersionInfo(player: player, video: video))
        #if DEBUG
            // `-player scrub` at launch opens a part of the controls, for the simulator check.
            return view.demo(UserDefaults.standard.string(forKey: "player").flatMap(PlayerDemo.init))
        #else
            return view
        #endif
    }

    /// What the player has to know.
    private var film: PlayerVideo {
        let playable = video.playable
        let episode = [playable?.episode, playable?.episodeName].compactMap { $0 }.joined(separator: "  ·  ")
        return PlayerVideo(
            url: video.url, headers: video.headers, title: playable?.title.name ?? video.name,
            subtitle: episode.isEmpty ? nil : episode)
    }

    private var offersNext: Bool { next != nil && !refusedNext && (isAtEnd || player.status == .ended) }

    private var offers: [PlayerOffer] {
        var offers: [PlayerOffer] = []
        if offer != nil { offers.append(PlayerOffer(id: "smaller", title: "Play a Smaller Version") { playSmaller() }) }
        if offersNext { offers.append(PlayerOffer(id: "next", title: "Next Episode") { onNext() }) }
        return offers
    }

    private func closeOffers() {
        offer = nil
        if offersNext { refusedNext = true }
        if player.status == .ended { dismiss() }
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
        // The offer can go away right before this runs.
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

/// Offers a smaller version when the video keeps stopping to load.
private struct SmallerOffer: ViewModifier {
    @ObservedObject var player: Player
    let hasResult: Bool
    @Binding var offer: Pick?
    let find: () -> Pick?
    @Environment(PickStore.self) private var picks

    func body(content: Content) -> some View {
        content
            .onChange(of: player.keepsWaiting) { _, keepsWaiting in
                guard keepsWaiting else { return }
                picks.learn(speed: player.speed, hadToWait: true)
                offer = find()
            }
            .task(id: offer == nil) {
                // Nobody wants a button over the whole film.
                guard offer != nil else { return }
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
