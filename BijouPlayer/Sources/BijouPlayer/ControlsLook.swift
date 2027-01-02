import PlayerRules
import SwiftUI

/// What there is to see over the film: a soft fade, the title, the bar with its times, and the preview.
struct ControlsLook: View {
    @ObservedObject var controls: PlayerControls
    @ObservedObject var previews: Previews
    private static let preview = CGSize(width: 400, height: 225)

    private var isVisible: Bool { controls.mode == .shown || controls.mode == .scrubbing }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.clear
            if isVisible { content.transition(.opacity) }
            WaitingSign(player: controls.player)
        }
        .animation(.easeOut(duration: 0.25), value: controls.mode)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private var content: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0), .init(color: .black.opacity(0.55), location: 0.5),
                    .init(color: .black.opacity(0.85), location: 1),
                ],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: controls.scrub == nil ? 460 : 640)
            if controls.scrub == nil { title }
            TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                GeometryReader { screen in bar(in: screen.size) }
            }
        }
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(controls.title).font(.title3).bold()
            if let subtitle = controls.subtitle { Text(subtitle).font(.callout).foregroundStyle(.secondary) }
        }
        .lineLimit(1)
        // Leaves the right side for the buttons.
        .frame(width: 1300, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, Place.side)
        .padding(.bottom, Place.row)
    }

    private func bar(in screen: CGSize) -> some View {
        let duration = controls.player.duration
        let position = controls.position
        let width = screen.width - 2 * Place.side
        let y = screen.height - Place.bar
        let isLong = duration >= 3600
        let isStrong = controls.isOnBar
        let height = isStrong ? 10.0 : 6
        return ZStack(alignment: .topLeading) {
            Capsule().fill(.white.opacity(0.3))
                .overlay(alignment: .leading) {
                    Rectangle().fill(.white.opacity(isStrong ? 1 : 0.8)).frame(width: width * part(position, duration))
                }
                .clipShape(.capsule)
                .overlay(alignment: .leading) {
                    // Where Back goes.
                    if let start = controls.scrub?.start {
                        Rectangle().fill(.white).frame(width: 4, height: 22)
                            .shadow(color: .black, radius: 2)
                            .offset(x: width * part(start, duration) - 2)
                    }
                }
                .frame(width: width, height: height)
                .position(x: screen.width / 2, y: y)
            HStack(spacing: 12) {
                if controls.isPaused, controls.scrub == nil { Image(systemName: "pause.fill") }
                Text(clockTime(controls.scrub?.start ?? position, withHours: isLong))
                Spacer()
                if duration > 0 { Text("-" + clockTime(duration - position, withHours: isLong)) }
            }
            .font(.caption.monospacedDigit())
            .frame(width: width)
            .position(x: screen.width / 2, y: y + 34)
            if let scrub = controls.scrub { preview(scrub, isLong: isLong, width: width, barY: y) }
        }
    }

    private func preview(_ scrub: Scrub, isLong: Bool, width: Double, barY: Double) -> some View {
        let x = Place.side + width * scrub.progress
        let half = Self.preview.width / 2
        return VStack(spacing: 14) {
            if previews.isDrawn {
                DrawnPreview(view: previews.view).frame(width: Self.preview.width, height: Self.preview.height)
                    .clipShape(.rect(cornerRadius: 12))
            } else if let picture = previews.picture {
                Image(decorative: picture, scale: 1).resizable().scaledToFit()
                    .frame(maxWidth: Self.preview.width, maxHeight: Self.preview.height)
                    .clipShape(.rect(cornerRadius: 12))
            }
            HStack(spacing: 12) {
                if let place = controls.ring { RingSign(place: place) }
                Text(clockTime(scrub.target, withHours: isLong)).font(.headline.monospacedDigit())
            }
        }
        .frame(width: Self.preview.width, height: 320, alignment: .bottom)
        .position(
            x: min(max(x, Place.side + half), Place.side + width - half),
            y: barY - 24 - 160)
    }

    private func part(_ time: Double, _ duration: Double) -> Double {
        let part = time / duration
        return part.isFinite ? min(max(part, 0), 1) : 0
    }
}

/// A small ring with a dot where the finger is.
private struct RingSign: View {
    let place: Double

    var body: some View {
        Circle().stroke(.white.opacity(0.5), lineWidth: 4)
            .overlay(alignment: .top) {
                Circle().fill(.white).frame(width: 10, height: 10).offset(y: -5)
            }
            .frame(width: 28, height: 28)
            .rotationEffect(.radians(place))
    }
}

/// Only when it takes a moment.
private struct WaitingSign: View {
    @ObservedObject var player: Player
    @State private var isLong = false

    var body: some View {
        ZStack {
            if isLong { ProgressView().scaleEffect(1.5).transition(.opacity) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: player.isWaiting) {
            guard player.isWaiting else { return isLong = false }
            try? await Task.sleep(for: .milliseconds(700))
            if !Task.isCancelled { withAnimation { isLong = true } }
        }
    }
}

/// What the app says about this version, and Start Over.
struct DetailsPanel: View {
    let details: AnyView
    let startOver: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 40) {
            details.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Button("Start Over", systemImage: "arrow.counterclockwise", action: startOver)
                .padding(.top, 24)
        }
        .padding(.horizontal, 24)
        .background(.regularMaterial, in: .rect(cornerRadius: 24))
        .padding(.horizontal, Place.side)
        .padding(.bottom, 50)
        .ignoresSafeArea()
    }
}
