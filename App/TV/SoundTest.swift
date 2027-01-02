import BijouPlayer
import SwiftUI

/// Does real 5.1 reach the receiver? Plain on purpose.
struct SoundTestApp: View {
    enum Screen { case testA, filmPlayer, warning, testB }

    @ObservedObject var player: Player
    @State private var screen = Screen.testA

    var body: some View {
        switch screen {
        case .testA:
            ClipScreen(
                player: player, title: "Sound test A", clips: Clip.all, audio: .standard,
                extras: [
                    ("Film player", { go(.filmPlayer) }), ("Sound test B (only if A fails)", { go(.warning) }),
                ])
        case .filmPlayer:
            FilmPlayerTest().onExitCommand { go(.testA) }
        case .warning:
            WarningScreen(start: { go(.testB) }, back: { go(.testA) })
                .onExitCommand { go(.testA) }
        case .testB:
            ClipScreen(
                player: player, title: "Sound test B: volume down!", clips: Clip.untouched, audio: .untouched,
                extras: [("Back to test A", { go(.testA) })]
            )
            .onExitCommand { go(.testA) }
        }
    }

    private func go(_ next: Screen) {
        player.stop()
        screen = next
    }
}

struct Clip: Identifiable {
    let id: String
    let title: String

    static let all = [
        Clip(id: "dolby-digital", title: "Dolby Digital 5.1"),
        Clip(id: "dolby-digital-plus", title: "Dolby Digital Plus 5.1"),
        Clip(id: "dts", title: "DTS 5.1"),
    ]
    /// Without Dolby Digital Plus: the receiver cannot decode it, so it would play as noise.
    static let untouched = all.filter { $0.id != "dolby-digital-plus" }

    var url: URL? { Bundle.main.url(forResource: id, withExtension: "mkv", subdirectory: "Clips") }
}

/// The same clips in the player that films use.
private struct FilmPlayerTest: View {
    @State private var playing: Video?

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            Text("Film player").font(.title2).bold()
            ForEach(Clip.all) { clip in
                Button {
                    playing = clip.url.map { Video(name: clip.title, url: $0) }
                } label: {
                    Text(clip.title).frame(width: 640)
                }
            }
        }
        .fullScreenCover(item: $playing) { VideoScreen(video: $0).presentationBackground(.black) }
    }
}

private struct ClipScreen: View {
    @ObservedObject var player: Player
    let title: String
    let clips: [Clip]
    let audio: Player.AudioMode
    let extras: [(title: String, action: () -> Void)]

    @State private var playing: String?
    @State private var missing: String?
    @State private var start: Task<Void, Never>?

    var body: some View {
        HStack(alignment: .top, spacing: 60) {
            VStack(alignment: .leading, spacing: 28) {
                Text(title).font(.title2).bold()
                ForEach(clips) { clip in
                    wideButton(clip.title) { play(clip) }
                }
                wideButton("Stop") {
                    start?.cancel()
                    playing = nil
                    player.stop()
                }
                Spacer()
                ForEach(extras, id: \.title) { wideButton($0.title, action: $0.action) }
            }
            .frame(width: 640)
            .focusSection()

            VStack(alignment: .leading, spacing: 20) {
                PlayerSurface(player: player)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .background(.black)
                    .accessibilityLabel("Test picture")
                Text(status)
                    .font(.headline)
                if let problem = missing ?? player.errorText {
                    Text(problem).foregroundStyle(.red)
                }
                // The audio session does not announce every change, so look twice a second.
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    FactsView(facts: player.facts(), log: player.audioLog())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onDisappear { start?.cancel() }
    }

    private var status: String {
        guard let playing, player.errorText == nil else { return "Choose a clip. Press it again to replay." }
        return "Playing: \(playing)"
    }

    private func wideButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).frame(maxWidth: .infinity) }
    }

    private func play(_ clip: Clip) {
        guard let url = clip.url else {
            missing = "\(clip.title) is missing from this build."
            return
        }
        missing = nil
        playing = clip.title
        start?.cancel()
        start = Task { await player.play(url, audio: audio) }
    }
}

private struct FactsView: View {
    let facts: [Player.Fact]
    let log: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Grid(alignment: .topLeading, horizontalSpacing: 24, verticalSpacing: 4) {
                ForEach(facts) { fact in
                    GridRow {
                        Text(fact.name).foregroundStyle(.secondary)
                        Text(fact.value)
                    }
                }
            }
            .font(.system(size: 24))
            ForEach(Array(log.enumerated()), id: \.offset) { _, line in
                Text(line).font(.system(size: 16, design: .monospaced)).lineLimit(1).foregroundStyle(.secondary)
            }
        }
    }
}

private struct WarningScreen: View {
    let start: () -> Void
    let back: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 36) {
            Label("Turn the Yamaha's volume all the way down first", systemImage: "exclamationmark.triangle.fill")
                .font(.title2).bold().foregroundStyle(.yellow)
            Text(
                "If the receiver does not recognize this signal, it plays as LOUD NOISE. That can damage speakers and ears."
            )
            Text(
                """
                1. Turn the volume on the Yamaha all the way down.
                2. On the Apple TV, open Settings > Video and Audio > Audio Format.
                3. Turn Change Format off. Turn Continuous Audio Connection off, if it is there.
                4. Start a clip and look at the Yamaha's display before you touch the volume.
                5. Only if it shows Dolby Digital or DTS: turn the volume up slowly.
                6. Put the settings back afterwards.
                """)
            HStack(spacing: 40) {
                Button("Go back", action: back)
                Button("The volume is all the way down", action: start)
            }
        }
        .frame(maxWidth: 1400, alignment: .leading)
    }
}
