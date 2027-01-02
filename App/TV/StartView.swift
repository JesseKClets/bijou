import SwiftUI

/// What is there until the video plays: its picture in the dark, the name, and a thin line that moves.
struct StartView: View {
    let name: String
    let picture: URL?
    var status = "Starting"

    var body: some View {
        ZStack {
            // On top of the black, so a picture with another shape does not make the screen larger.
            Color.black.overlay { WebImage(url: picture) { Color.clear }.opacity(0.3) }.clipped()
            VStack(spacing: 32) {
                Text(name).font(.title2).bold().multilineTextAlignment(.center).lineLimit(2)
                MovingLine()
            }
            .frame(maxWidth: 1100)
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(status)")
    }
}

private struct MovingLine: View {
    private static let width: CGFloat = 360
    private static let part: CGFloat = 110
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // With Reduce Motion it only gets a little lighter and darker.
        TimelineView(.animation(minimumInterval: reduceMotion ? 0.1 : nil)) { time in
            let wave = (1 - cos(time.date.timeIntervalSinceReferenceDate * .pi / 1.2)) / 2
            Capsule().fill(.white.opacity(0.2))
                .overlay(alignment: .leading) {
                    Capsule().fill(.white.opacity(reduceMotion ? 0.3 + 0.5 * wave : 0.9))
                        .frame(width: reduceMotion ? Self.width : Self.part)
                        .offset(x: reduceMotion ? 0 : (Self.width - Self.part) * wave)
                }
                .frame(width: Self.width, height: 4)
        }
    }
}
