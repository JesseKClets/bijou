import PlayerRules
import SwiftUI
import UIKit

#if DEBUG
    /// What to open by itself, for the simulator check.
    public enum PlayerDemo: String, Sendable { case controls, subtitles, audio, details, scrub }
#endif

/// A film on the whole screen with everything to control it. It knows nothing about where the film comes from.
public struct PlayerView<Details: View>: View {
    @ObservedObject private var player: Player
    @StateObject private var controls: PlayerControls
    private let video: PlayerVideo
    private let isShown: Bool
    private let offers: [PlayerOffer]
    private let onCloseOffers: () -> Void
    private let onExit: () -> Void
    private let details: Details?
    #if DEBUG
        private var demo: PlayerDemo?
    #endif

    /// - Parameters:
    ///   - isShown: Not while the app still shows something else on top. Only Back works then.
    ///   - offers: Buttons at the bottom right, such as the next episode.
    ///   - onCloseOffers: The user pressed Back while they were there.
    ///   - details: What is under Version. Nothing means no such button.
    public init(
        player: Player, video: PlayerVideo, isShown: Bool = true, offers: [PlayerOffer] = [],
        onCloseOffers: @escaping () -> Void = {},
        onExit: @escaping () -> Void, details: Details?
    ) {
        self.player = player
        _controls = StateObject(wrappedValue: PlayerControls(player))
        self.video = video
        self.isShown = isShown
        self.offers = offers
        self.onCloseOffers = onCloseOffers
        self.onExit = onExit
        self.details = details
    }

    #if DEBUG
        public func demo(_ demo: PlayerDemo?) -> Self {
            var view = self
            view.demo = demo
            return view
        }
    #endif

    public var body: some View {
        ZStack {
            PlayerSurface(player: player)
            SubtitleView(player: player, covered: covered).animation(.easeOut(duration: 0.25), value: covered)
            layer
        }
        .ignoresSafeArea()
        // No screen saver during a film, but a paused or finished one may get it.
        .onChange(of: player.status, initial: true) { _, status in
            UIApplication.shared.isIdleTimerDisabled = status != .paused && status != .ended
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private var layer: some View {
        var layer = ControlsLayer(controls: controls, details: details.map { AnyView($0) })
        #if DEBUG
            layer.demo = player.status == .playing ? demo : nil
        #endif
        controls.title = video.title
        controls.subtitle = video.subtitle
        controls.onExit = onExit
        controls.onCloseOffers = onCloseOffers
        return layer.onChange(of: offers.map(\.id), initial: true) { controls.set(offers) }
            .onChange(of: isShown, initial: true) { controls.show(isShown) }
    }

    /// How much of the bottom is taken, so the subtitles go above it.
    private var covered: Double {
        switch controls.mode {
        case .hidden: offers.isEmpty ? 0 : 0.16
        case .shown: controls.isMenuOpen ? 0.6 : 0.32
        case .scrubbing: 0.5
        case .details: 0.42
        }
    }
}

private struct ControlsLayer: UIViewControllerRepresentable {
    let controls: PlayerControls
    let details: AnyView?
    #if DEBUG
        var demo: PlayerDemo?
    #endif

    /// Whether the demo was shown already.
    final class Coordinator { var isDone = false }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> ControlsController {
        ControlsController(controls: controls, details: details)
    }

    static func dismantleUIViewController(_ controller: ControlsController, coordinator: Coordinator) {
        controller.leave()
    }

    func updateUIViewController(_ controller: ControlsController, context: Context) {
        #if DEBUG
            guard let demo, !context.coordinator.isDone else { return }
            context.coordinator.isDone = true
            Task {
                // The menus need the tracks.
                try? await Task.sleep(for: .seconds(1))
                controller.show(demo)
            }
        #endif
    }
}
