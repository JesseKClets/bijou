import AetherEngine
import AVFoundation
import Combine
import MediaPlayer
import PlayerRules
import UIKit
import os

/// What to play. The app knows where it comes from, and the player does not.
public struct PlayerVideo: Sendable {
    /// Can hold a key. Never show or log it.
    public let url: URL
    public var headers: [String: String]
    public let title: String
    /// Such as the season and episode.
    public let subtitle: String?
    /// In seconds.
    public var start: Double?
    /// What the user picked the last time.
    public var choice: TrackChoice
    /// The languages to speak, the best first. Without any of them the file decides.
    public var languages: [Language]

    public init(
        url: URL, headers: [String: String] = [:], title: String, subtitle: String? = nil, start: Double? = nil,
        choice: TrackChoice = .init(), languages: [Language] = []
    ) {
        self.url = url
        self.headers = headers
        self.title = title
        self.subtitle = subtitle
        self.start = start
        self.choice = choice
        self.languages = languages
    }
}

/// The only code that knows AetherEngine, so it can be replaced.
@MainActor
public final class Player: ObservableObject {
    public enum AudioMode {
        /// The engine's defaults.
        case standard
        /// Dolby Digital and DTS go out untouched, disguised as stereo PCM. Experimental.
        /// A receiver that does not recognize the signal plays loud noise.
        case untouched
    }

    public enum Use {
        /// Only the picture, for the sound test.
        case test
        /// With everything a film needs, for `PlayerView`.
        case film
    }

    public enum Status: Sendable { case loading, playing, paused, ended, failed }

    public struct Fact: Identifiable {
        public let name: String
        public let value: String
        public var id: String { name }
    }

    /// The engine's own words, which can contain a link. Only for the sound test, which plays files in the app.
    @Published public private(set) var errorText: String?
    @Published public private(set) var status = Status.loading
    /// It stopped to load, or it is on its way to another spot.
    @Published private(set) var isWaiting = false
    /// What the sound in the file is, such as "Dolby 5.1".
    @Published public private(set) var sound: String?
    @Published public private(set) var tracks = Tracks()
    /// What the user picked, to start with and to remember.
    @Published public private(set) var choice = TrackChoice()

    /// The video keeps stopping to load, so a smaller version would be better.
    @Published public private(set) var keepsWaiting = false
    public var hadToWait: Bool { waits.hadToWait }
    /// What the connection reached at its best while playing.
    public var speed: Double? { speedMeter.speed }
    private var speedMeter = SpeedMeter(span: 5)
    private var waits = WaitCounter()

    let engine = AetherEngine()
    /// For the simulator check.
    @Published public private(set) var hasShownSubtitles = false
    /// Moves the subtitles for this video only.
    @Published var shift = SubtitleShift.none {
        didSet { readSubtitlesAhead() }
    }
    /// Where a jump goes that is not there yet.
    private(set) var target: Double?
    private var jumping: Task<Void, Never>?
    /// It plays as soon as the jump is done.
    private(set) var playsAfterJump = false
    private var leaving: Set<AnyCancellable> = []
    private var watching: Set<AnyCancellable> = []
    private var isLoaded = false
    /// The user picked subtitles, or the remembered ones are on.
    private var hasSubtitles = false
    private var returning: Task<Void, Never>?
    private var spot: ReturnSpot?
    /// Where the film was when the app stopped being active. Later it can be 0 already.
    private var leftAt: Double?
    private static let log = PlayerLog()

    public init(for use: Use = .test) {
        // Nobody else does it, see "Who owns the audio session" in the host guide.
        // It happens after the TV has switched its picture mode, and right before the sound starts.
        engine.nativeAudioSessionActivationEnabled = true
        engine.deactivatesAudioSessionOnStop = true
        let log = Self.log
        // Called from any thread.
        EngineLog.handler = { @Sendable line in log.add(line) }
        guard use == .film else { return }
        // tvOS takes the video away when the user leaves the app. It comes back paused, at the same spot.
        engine.automaticallyRestoresForegroundVideo = true
        NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)
            .sink { [weak self] _ in self?.leftAt = self?.position }
            .store(in: &leaving)
        engine.$needsForegroundVideoRestore.removeDuplicates()
            .sink { [weak self] isGone in if isGone { self?.keepSpot() } }
            .store(in: &leaving)
        // So Siri and the iPhone know what is on, and can play and pause it.
        engine.ownsVideoNowPlayingSession = true
        engine.ownsVideoNowPlayingCommands = true
        engine.ownsSoftwareNowPlaying = true
        engine.$playbackPhase.map { phase in
            switch phase {
            case .seeking, .rebuffering, .stalled: true
            default: false
            }
        }
        .removeDuplicates().assign(to: &$isWaiting)
        engine.$playbackPhase.compactMap(Self.status).removeDuplicates().assign(to: &$status)
        engine.$audioTracks.combineLatest(engine.$activeAudioTrackIndex, engine.$audioDelivery)
            .map { tracks, active, delivery in
                if delivery == .droppedNoPipeline { return "No sound: unknown format" }
                let track = tracks.first { $0.id == active } ?? tracks.first
                let label = track.map { SoundFormat.label(codec: $0.codec, channels: $0.channels) }
                return label?.isEmpty == false ? label : nil
            }
            .removeDuplicates().assign(to: &$sound)
        engine.diagnostics.$liveTelemetry.compactMap { $0?.demuxerBytesFetched }
            .sink { [weak self] in self?.speedMeter.add(bytes: $0, at: ProcessInfo.processInfo.systemUptime) }
            .store(in: &watching)
        engine.$playbackPhase.removeDuplicates().scan((PlaybackPhase.idle, PlaybackPhase.idle)) { ($0.1, $1) }
            .sink { [weak self] in self?.countWaits(from: $0.0, to: $0.1) }
            .store(in: &watching)
        // Otherwise the engine reads the video twice. Only needed for earlier subtitles, see `readSubtitlesAhead`.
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

    private func countWaits(from old: PlaybackPhase, to new: PlaybackPhase) {
        let now = ProcessInfo.processInfo.systemUptime
        func isJump(_ phase: PlaybackPhase) -> Bool { [.idle, .loading, .seeking].contains(phase) }
        // Both the start and the end of it, because loading goes on after a jump.
        if isJump(old) || isJump(new) { return waits.jump(at: now) }
        switch new {
        case .rebuffering, .stalled:
            // Loading and then reconnecting is one wait.
            guard old == .playing else { return }
            if waits.wait(at: now) { keepsWaiting = true }
        default: break
        }
    }

    public func play(_ url: URL, audio: AudioMode) async {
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

    public func play(_ video: PlayerVideo) async {
        guard !Task.isCancelled else { return }
        choice = video.choice
        Self.log.start(recording: false)
        for secret in [video.url.absoluteString, video.url.path(percentEncoded: true)] + video.headers.values {
            EngineLog.registerSecret(secret)
        }
        var about: [String: Any] = [MPMediaItemPropertyTitle: video.title]
        about[MPMediaItemPropertyArtist] = video.subtitle
        engine.setNowPlayingInfo(about)
        var options = LoadOptions()
        options.httpHeaders = video.headers
        options.matchContentEnabled = Self.matchesContent
        // The first one that the file has. Without any of them the file decides.
        options.preferredAudioLanguages = video.languages.map(\.code)
        do {
            try await engine.load(url: video.url, startPosition: video.start, options: options)
            isLoaded = true
            showRememberedSubtitles()
        } catch is CancellationError {
            // The screen closed.
        } catch {
            if !Task.isCancelled { status = .failed }
        }
    }

    public func choose(sound track: MediaTrack) {
        guard track.id != tracks.sound else { return }
        if let language = track.language { choice.audio = language }
        engine.selectAudioTrack(index: track.id)
    }

    public func choose(_ subtitle: Tracks.Subtitle) {
        if let picked = tracks.choice(for: subtitle) { choice.subtitles = picked }
        show(subtitle)
    }

    /// Subtitles in the video itself have to be read before their time to show them earlier. Files are there completely.
    private func readSubtitlesAhead() {
        let isInVideo = if case .track = tracks.subtitle { true } else { false }
        let ahead = isInVideo ? max(-shift.seconds, 0) : 0
        if engine.maximumSubtitleAdvanceSeconds != ahead { engine.maximumSubtitleAdvanceSeconds = ahead }
    }

    /// Subtitle files outside the video.
    public func add(_ files: [SubtitleSources]) {
        tracks.files = files
        showRememberedSubtitles()
    }

    private func showRememberedSubtitles() {
        guard isLoaded, !hasSubtitles, let subtitle = tracks.remembered(choice) else { return }
        show(subtitle)
    }

    private func show(_ subtitle: Tracks.Subtitle) {
        hasSubtitles = true
        tracks.subtitle = subtitle
        readSubtitlesAhead()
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

    /// On an Apple TV a film could start at the beginning after a return, although the engine loaded the right spot.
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

    func subtitlesAreShown() { if !hasShownSubtitles { hasShownSubtitles = true } }

    /// The film is not surely at the right spot yet, so its position must not be saved.
    public var isReturning: Bool { spot != nil }

    public var position: Double { engine.clock.currentTime }
    public var duration: Double { engine.duration }

    func togglePlayPause() {
        // It is on its way, and would play there.
        if playsAfterJump { return pause() }
        engine.togglePlayPause()
    }

    func pause() {
        playsAfterJump = false
        engine.pause()
    }
    func resume() { engine.play() }

    func skip(_ seconds: Double) {
        guard duration > 0 else { return }
        // From where the last skip goes, so quick presses add up.
        jump(to: (target ?? position) + seconds)
    }

    func play(from seconds: Double) {
        playsAfterJump = true
        jump(to: seconds)
    }

    private func jump(to seconds: Double) {
        // The user chose another spot, so the one from before leaving the app does not count anymore.
        returning?.cancel()
        spot = nil
        let goal = duration > 0 ? min(max(seconds, 0), duration) : max(seconds, 0)
        target = goal
        jumping?.cancel()
        jumping = Task {
            await engine.seek(to: goal)
            guard !Task.isCancelled else { return }
            target = nil
            guard playsAfterJump else { return }
            playsAfterJump = false
            engine.play()
        }
    }

    /// The system moves the film itself.
    func forgetJump() {
        jumping?.cancel()
        target = nil
        playsAfterJump = false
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

    /// Before loading the same video once more.
    public func startAgain() {
        stop()
        isLoaded = false
        hasSubtitles = false
        tracks.subtitle = .off
        readSubtitlesAhead()
        status = .loading
    }

    public func stop() {
        returning?.cancel()
        spot = nil
        forgetJump()
        engine.stop()
    }

    /// What the picture in the file is, such as "HEVC" and "4K HDR".
    public var pictureFacts: [String] {
        let size = PictureFormat.size(width: Int(engine.sourceVideoWidth), height: Int(engine.sourceVideoHeight))
        let range: String? =
            switch engine.sourceVideoFormat {
            case .sdr: nil
            case .hdr10: "HDR"
            case .hdr10Plus: "HDR10+"
            case .dolbyVision: "Dolby Vision"
            case .hlg: "HLG"
            }
        let picture = [size, range].compactMap { $0 }.joined(separator: " ")
        return [
            engine.sourceVideoCodecName.map(PictureFormat.codec), picture.isEmpty ? nil : picture,
            engine.sourceVideoFrameRate.flatMap(PictureFormat.frames),
        ].compactMap { $0 }
    }

    /// What the engine and tvOS say about the current sound.
    public func facts() -> [Fact] {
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
    public func audioLog() -> [String] { Self.log.lines() }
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
