import AetherEngine
import AVKit
import BijouCore
import Combine
import os
import SwiftUI

/// The only code that knows AetherEngine, so it can be replaced.
@MainActor
final class Player: ObservableObject {
    enum AudioMode {
        /// The engine's defaults.
        case standard
        /// Dolby Digital and DTS go out untouched, disguised as stereo PCM. Experimental.
        /// A receiver that does not recognize the signal plays loud noise.
        case untouched
    }

    enum Screen {
        /// Only `PlayerSurface` shows the picture.
        case own
        /// Apple's `AVPlayerViewController` shows `systemPlayer`, except when `drawsOwnPicture` says it cannot.
        case system
    }

    enum Status { case loading, playing, paused, ended, failed }

    struct Fact: Identifiable {
        let name: String
        let value: String
        var id: String { name }
    }

    /// The engine's own words, which can contain a link. Only for the sound test, which plays files in the app.
    @Published private(set) var errorText: String?
    @Published private(set) var status = Status.loading
    @Published private(set) var systemPlayer: AVPlayer?
    /// The engine decodes this video itself, and Apple's player would stay black.
    @Published private(set) var drawsOwnPicture = false
    /// What the sound in the file is, such as "Dolby 5.1".
    @Published private(set) var sound: String?
    @Published private(set) var tracks = Tracks()
    /// What the user picked, to start with and to remember.
    @Published private(set) var choice = TrackChoice()

    /// Lists the sound tracks in Apple's own sound button. `false` turns that off: films then load like in v0.0.10, and
    /// our own button gets the Audio menu back. Test on the receiver after changing it.
    static let usesAppleSoundMenu = true

    let engine = AetherEngine()
    private let screen: Screen
    private var skipTarget: Double?
    private var skipping: Task<Void, Never>?
    private var leaving: Set<AnyCancellable> = []
    private var watching: Set<AnyCancellable> = []
    private var isLoaded = false
    private var soundWatch = SoundWatch()
    /// The user picked subtitles, or the remembered ones are on.
    private var hasSubtitles = false
    private var returning: Task<Void, Never>?
    private var spot: ReturnSpot?
    /// Where the film was when the app stopped being active. Later it can be 0 already.
    private var leftAt: Double?
    private static let log = PlayerLog()

    init(screen: Screen = .own) {
        self.screen = screen
        // AVPlayerViewController does this itself, see "Who owns the audio session" in the host guide.
        engine.nativeAudioSessionActivationEnabled = screen == .own
        engine.deactivatesAudioSessionOnStop = true
        let log = Self.log
        // Called from any thread.
        EngineLog.handler = { @Sendable line in log.add(line) }
        guard screen == .system else { return }
        // tvOS takes the video away when the user leaves the app. It comes back paused, at the same spot.
        engine.automaticallyRestoresForegroundVideo = true
        NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)
            .sink { [weak self] _ in self?.leftAt = self?.position }
            .store(in: &leaving)
        engine.$needsForegroundVideoRestore.removeDuplicates()
            .sink { [weak self] isGone in if isGone { self?.keepSpot() } }
            .store(in: &leaving)
        engine.$currentAVPlayer.assign(to: &$systemPlayer)
        engine.$videoRoute.map { $0 == .software || $0 == .audio }.removeDuplicates().assign(to: &$drawsOwnPicture)
        engine.$playbackPhase.compactMap(Self.status).removeDuplicates().assign(to: &$status)
        engine.$audioTracks.combineLatest(engine.$activeAudioTrackIndex, engine.$audioDelivery)
            .map { tracks, active, delivery in
                if delivery == .droppedNoPipeline { return "No sound: unknown format" }
                let track = tracks.first { $0.id == active } ?? tracks.first
                let label = track.map { SoundFormat.label(codec: $0.codec, channels: $0.channels) }
                return label?.isEmpty == false ? label : nil
            }
            .removeDuplicates().assign(to: &$sound)
        engine.$activeAudioTrackIndex.removeDuplicates()
            .sink { [weak self] in self?.rememberSound($0) }
            .store(in: &watching)
        // There is no button to shift subtitles yet, and without this the engine reads the video twice.
        engine.maximumSubtitleAdvanceSeconds = 0
        engine.$audioTracks.combineLatest(engine.$activeAudioTrackIndex, engine.$subtitleTracks)
            .sink { [weak self] sounds, sound, subtitles in
                // Empty for a moment while the engine changes the sound track.
                guard let self, !sounds.isEmpty || !subtitles.isEmpty else { return }
                var tracks = tracks
                tracks.sounds = sounds.map(MediaTrack.init(sound:))
                tracks.sound = sound
                tracks.subtitles = subtitles.filter { !$0.isExternal }.map(MediaTrack.init(subtitle:))
                if tracks != self.tracks { self.tracks = tracks }
            }
            .store(in: &watching)
    }

    func play(_ url: URL, audio: AudioMode) async {
        // Stop was pressed before this began.
        guard !Task.isCancelled else { return }
        errorText = nil
        Self.log.start(recording: true)
        var options = LoadOptions()
        if audio == .untouched {
            options.audioBitstreamPassthroughCodecs = [.ac3, .dts]
        }
        do {
            try await engine.load(url: url, options: options)
        } catch is CancellationError {
            // A newer clip replaced this one.
        } catch {
            errorText = error.localizedDescription
        }
    }

    /// Plays a stream in Apple's player. `url` and `headers` can hold a key.
    func play(
        _ url: URL, headers: [String: String], name: String, from start: Double? = nil, choice: TrackChoice = .init()
    )
        async
    {
        guard !Task.isCancelled else { return }
        self.choice = choice
        Self.log.start(recording: false)
        for secret in [url.absoluteString, url.path(percentEncoded: true)] + headers.values {
            EngineLog.registerSecret(secret)
        }
        let title = AVMutableMetadataItem()
        title.identifier = .commonIdentifierTitle
        title.value = name as NSString
        title.extendedLanguageTag = "und"
        engine.setExternalMetadata([title])
        var options = LoadOptions()
        options.httpHeaders = headers
        options.matchContentEnabled = Self.matchesContent
        // Only changes a film with more than one sound track. With one, the engine lists nothing and loads as always.
        options.nativeAudioTrackMenu = Self.usesAppleSoundMenu
        // Only after the user picked a sound track once. Otherwise the file decides, as always.
        if let audio = choice.audio { options.preferredAudioLanguages = [audio.code] }
        do {
            try await engine.load(url: url, startPosition: start, options: options)
            isLoaded = true
            soundWatch.start(with: engine.activeAudioTrackIndex)
            showRememberedSubtitles()
        } catch is CancellationError {
            // The screen closed.
        } catch {
            if !Task.isCancelled { status = .failed }
        }
    }

    func choose(sound track: MediaTrack) {
        guard track.id != tracks.sound else { return }
        if let language = track.language { choice.audio = language }
        engine.selectAudioTrack(index: track.id)
    }

    /// For a pick in Apple's menu, which the engine carries out by itself.
    private func rememberSound(_ id: MediaTrack.ID?) {
        guard soundWatch.changed(to: id) else { return }
        if let language = tracks.sounds.first(where: { $0.id == id })?.language { choice.audio = language }
    }

    func choose(_ subtitle: Tracks.Subtitle) {
        switch subtitle {
        case .off: choice.subtitles = .off
        case .file(let file): choice.subtitles = .init(language: file.language)
        case .track(let id):
            if let track = tracks.subtitles.first(where: { $0.id == id }), let language = track.language {
                choice.subtitles = .init(
                    language: language, isForced: track.isForced, isHearingImpaired: track.isHearingImpaired)
            }
        }
        show(subtitle)
    }

    /// Files that add-ons found, the best first.
    func add(_ groups: [SubtitleGroup]) {
        tracks.groups = groups
        showRememberedSubtitles()
    }

    private func showRememberedSubtitles() {
        guard isLoaded, !hasSubtitles, let wanted = choice.subtitles, wanted.language != nil else { return }
        if let track = choice.subtitles(in: tracks.subtitles) {
            show(.track(track.id))
        } else if !wanted.isForced,
            let file = tracks.groups.first(where: { $0.language == wanted.language })?.files.first
        {
            show(.file(file))
        }
    }

    private func show(_ subtitle: Tracks.Subtitle) {
        hasSubtitles = true
        tracks.subtitle = subtitle
        switch subtitle {
        case .off: engine.clearSubtitle()
        case .track(let id): engine.selectSubtitleTrack(index: id)
        case .file(let file):
            // Its link can hold a key too.
            for secret in [file.url.absoluteString, file.url.path(percentEncoded: true)] {
                EngineLog.registerSecret(secret)
            }
            let known = engine.externalSubtitleTrackIDs(for: file.url).first
            let id =
                known
                ?? engine.addExternalSubtitleTrack(
                    ExternalSubtitleTrack(
                        url: file.url, language: file.language.code, formatHint: Self.format(file.url))
                ).id
            engine.selectSubtitleTrack(index: id)
        }
    }

    /// Add-ons often give links without an ending. Those are SRT files.
    private static func format(_ url: URL) -> String? {
        ["srt", "vtt", "ass", "ssa"].contains(url.pathExtension.lowercased()) ? nil : "srt"
    }

    /// Apple's player can start at the beginning after a return, although the engine loaded the right spot.
    private func keepSpot() {
        let now = leftAt ?? position
        leftAt = nil
        returning?.cancel()
        spot = ReturnSpot(spot?.next(leavingAt: now) ?? now)
        guard spot != nil else { return }
        returning = Task { [weak self] in
            while true {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self, !Task.isCancelled else { return }
                if spot?.isDone != false || status == .failed || status == .ended { return spot = nil }
                // Not while the video is away, loading or seeking.
                let phase = engine.playbackPhase
                guard !engine.needsForegroundVideoRestore, phase == .playing || phase == .paused else { continue }
                if let target = spot?.check(position: position, isPlaying: phase == .playing) {
                    await engine.seek(to: target)
                }
            }
        }
    }

    /// The film is not surely at the right spot yet, so its position must not be saved.
    var isReturning: Bool { spot != nil }

    var position: Double { engine.clock.currentTime }
    var duration: Double { engine.duration }

    func togglePlayPause() { engine.togglePlayPause() }

    func skip(_ seconds: Double) {
        guard duration > 0 else { return }
        // From where the last skip goes, so quick presses add up.
        let target = min(max((skipTarget ?? position) + seconds, 0), duration)
        skipTarget = target
        skipping?.cancel()
        skipping = Task {
            await engine.seek(to: target)
            if !Task.isCancelled { skipTarget = nil }
        }
    }

    /// Match Content in the Apple TV's settings.
    private static var matchesContent: Bool {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first?.windows.first?.avDisplayManager.isDisplayCriteriaMatchingEnabled ?? true
    }

    /// Nothing for the moments before and after a video.
    nonisolated private static func status(_ phase: PlaybackPhase) -> Status? {
        switch phase {
        case .idle: nil
        case .loading: .loading
        case .playing, .seeking, .rebuffering, .stalled: .playing
        case .paused: .paused
        case .ended: .ended
        case .error: .failed
        }
    }

    func stop() {
        returning?.cancel()
        spot = nil
        engine.stop()
    }

    /// What the engine and tvOS say about the current sound.
    func facts() -> [Fact] {
        let track = engine.audioTracks.first { $0.id == engine.activeAudioTrackIndex } ?? engine.audioTracks.first
        let session = AVAudioSession.sharedInstance()
        let outputs = session.currentRoute.outputs.map {
            "\($0.portName) (\($0.portType.rawValue), \($0.channels?.count ?? 0) ch)"
        }
        return [
            Fact(name: "State", value: "\(engine.state)"),
            Fact(name: "Engine route", value: "\(engine.videoRoute)"),
            Fact(name: "Audio delivery", value: engine.audioDelivery.rawValue),
            Fact(name: "Audio pipeline", value: engine.activeAudioDecoder ?? "-"),
            Fact(
                name: "Audio in file",
                value: track.map { "\($0.codec), \($0.channels) ch, \($0.channelLayout ?? "?")" } ?? "-"),
            Fact(name: "tvOS output", value: outputs.isEmpty ? "none" : outputs.joined(separator: ", ")),
            Fact(
                name: "tvOS channels",
                value: "\(session.outputNumberOfChannels) now, \(session.maximumOutputNumberOfChannels) max"),
            Fact(name: "tvOS sample rate", value: "\(Int(session.sampleRate)) Hz"),
        ]
    }

    /// The engine's latest messages about sound.
    func audioLog() -> [String] { Self.log.lines() }
}

/// The picture.
struct PlayerSurface: View {
    @ObservedObject var player: Player

    var body: some View {
        AetherPlayerSurface(engine: player.engine)
    }
}

private final class PlayerLog: Sendable {
    private struct Stored {
        var isRecording = false
        var lines: [String] = []
    }
    private let stored = OSAllocatedUnfairLock(initialState: Stored())

    func add(_ line: String) {
        guard line.contains("Audio") || line.contains("Passthrough") || line.contains("RemoteIO") else { return }
        stored.withLock { if $0.isRecording { $0.lines = ($0.lines + [line]).suffix(6) } }
    }

    func start(recording: Bool) { stored.withLock { $0 = Stored(isRecording: recording) } }
    func lines() -> [String] { stored.withLock { $0.lines } }
}
