import AetherEngine
import AVFAudio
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

    struct Fact: Identifiable {
        let name: String
        let value: String
        var id: String { name }
    }

    @Published private(set) var errorText: String?

    fileprivate let engine = AetherEngine()
    private let log = PlayerLog()

    init() {
        // There is no AVPlayerViewController to do this, see "Who owns the audio session" in the host guide.
        engine.nativeAudioSessionActivationEnabled = true
        engine.deactivatesAudioSessionOnStop = true
        let log = log
        // Called from any thread.
        EngineLog.handler = { @Sendable line in log.add(line) }
    }

    func play(_ url: URL, audio: AudioMode) async {
        // Stop was pressed before this began.
        guard !Task.isCancelled else { return }
        errorText = nil
        log.clear()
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

    func stop() {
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
    func audioLog() -> [String] { log.lines() }
}

/// The picture.
struct PlayerSurface: View {
    @ObservedObject var player: Player

    var body: some View {
        AetherPlayerSurface(engine: player.engine)
    }
}

private final class PlayerLog: Sendable {
    private let stored = OSAllocatedUnfairLock(initialState: [String]())

    func add(_ line: String) {
        guard line.contains("Audio") || line.contains("Passthrough") || line.contains("RemoteIO") else { return }
        stored.withLock { $0 = ($0 + [line]).suffix(6) }
    }

    func clear() { stored.withLock { $0 = [] } }
    func lines() -> [String] { stored.withLock { $0 } }
}
