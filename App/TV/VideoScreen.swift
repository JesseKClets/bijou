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
}

/// Plays one video on the whole screen: in Apple's player, or in our own view if Apple's cannot show the picture.
struct VideoScreen: View {
    let video: Video
    @StateObject private var player = Player(screen: .system)
    @State private var showsSound = false
    @State private var shownSound: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(WatchStore.self) private var watched

    var body: some View {
        ZStack {
            Color.black
            if player.status == .failed {
                ContentUnavailableView {
                    Label("Can't play this stream", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("Try another one.")
                } actions: {
                    Button("Back") { dismiss() }
                }
            } else if player.drawsOwnPicture {
                OwnPicture(player: player, name: video.name)
            } else {
                SystemPlayer(player: player)
                if player.systemPlayer == nil { ProgressView() }
            }
        }
        .overlay(alignment: .topTrailing) {
            if showsSound, let sound = player.sound {
                Text(sound)
                    .font(.caption)
                    .padding(.horizontal, 20).padding(.vertical, 10)
                    .background(.regularMaterial, in: .capsule)
                    .padding(60)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .ignoresSafeArea()
        .task {
            let start = video.playable.flatMap(watched.history.position)
            await player.play(video.url, headers: video.headers, name: video.name, from: start)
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
        .task(id: player.status == .playing ? player.sound : nil) {
            // Once, and not again after every pause.
            guard player.status == .playing, player.sound != shownSound else {
                return withAnimation { showsSound = false }
            }
            shownSound = player.sound
            withAnimation { showsSound = player.sound != nil }
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            withAnimation { showsSound = false }
        }
        .onChange(of: player.status) { _, status in
            guard status == .ended else { return }
            remember(ended: true)
            dismiss()
        }
        .onDisappear {
            if player.status != .ended { remember() }
            player.stop()
        }
        .saysReady("player", showsSound)
    }

    private func remember(ended: Bool = false) {
        guard let playable = video.playable, ended || !player.isReturning else { return }
        watched.record(playable, position: ended ? player.duration : player.position, duration: player.duration)
    }
}

/// Apple's player screen. It also starts the sound, see "Who owns the audio session" in the engine's guide.
private struct SystemPlayer: UIViewControllerRepresentable {
    let player: Player

    @MainActor final class Coordinator { var link: AnyCancellable? }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        // The engine switches the TV to the right frame rate and HDR itself.
        controller.appliesPreferredDisplayCriteriaAutomatically = false
        controller.allowsPictureInPicturePlayback = false
        // Directly, and not through a SwiftUI update, so it is there before the engine starts to play.
        context.coordinator.link = player.$systemPlayer.sink { [weak controller] in controller?.player = $0 }
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {}

    static func dismantleUIViewController(_ controller: AVPlayerViewController, coordinator: Coordinator) {
        coordinator.link = nil
        controller.player = nil
    }
}

/// For formats that Apple's player shows as a black screen. Simple controls: play, pause, and 10 seconds back or on.
private struct OwnPicture: View {
    @ObservedObject var player: Player
    let name: String
    @State private var touched = Date.now
    @State private var showsControls = true
    @FocusState private var isFocused: Bool

    var body: some View {
        PlayerSurface(player: player)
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
                default: touched = .now
                }
            }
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
