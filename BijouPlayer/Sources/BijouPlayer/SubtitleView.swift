import AetherEngine
import Combine
import PlayerRules
import SwiftUI

/// The subtitles over the picture, in the style from the Apple TV's settings (Accessibility, Subtitles and Captioning).
struct SubtitleView: View {
    private let player: Player
    @StateObject private var feed: SubtitleFeed

    /// How much of the bottom is taken, from 0 to 1.
    private let covered: Double

    init(player: Player, covered: Double = 0) {
        self.player = player
        _feed = StateObject(wrappedValue: SubtitleFeed(player))
        self.covered = covered
    }

    var body: some View {
        GeometryReader { screen in
            ZStack {
                ForEach(feed.pictures) { cue in
                    if case .image(let image) = cue.body {
                        let place = feed.place(of: image, in: screen.size)
                        Image(decorative: image.cgImage, scale: 1).resizable()
                            .frame(width: place.width, height: place.height)
                            .position(x: place.midX, y: place.midY)
                    }
                }
                VStack {
                    lines(feed.texts.filter(\.isAtTop), height: screen.size.height)
                    Spacer()
                    lines(feed.texts.filter { !$0.isAtTop }, height: screen.size.height)
                }
                .padding(.top, screen.size.height * 0.06)
                .padding(.bottom, screen.size.height * max(covered, 0.06))
                .frame(maxWidth: .infinity)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: feed.texts.isEmpty) { _, isEmpty in if !isEmpty { player.subtitlesAreShown() } }
    }

    private func lines(_ cues: [SubtitleCue], height: Double) -> some View {
        VStack(spacing: 8) {
            ForEach(cues) { cue in
                Text(feed.text(of: cue))
                    .font(.system(size: height * 0.05 * feed.style.sizeScale, weight: .medium))
                    .multilineTextAlignment(.center)
                    .shadow(color: .black, radius: 2)
                    .shadow(color: .black.opacity(0.8), radius: 6)
                    .padding(.horizontal, 16).padding(.vertical, 4)
                    .background(feed.background, in: .rect(cornerRadius: 8))
            }
        }
        .frame(maxWidth: 1500)
    }
}

/// Only changes when other subtitles must show, so the picture is not redrawn all the time.
@MainActor
private final class SubtitleFeed: ObservableObject {
    @Published private(set) var texts: [SubtitleCue] = []
    @Published private(set) var pictures: [SubtitleCue] = []
    @Published private(set) var style = SubtitleCaptionStyle.current()
    private let engine: AetherEngine
    private var watching: SubtitleCaptionStyle.Observation?

    init(_ player: Player) {
        engine = player.engine
        let time = engine.clock.$sourceTime.combineLatest(player.$shift).map { $0 - $1.seconds }
        let cues = engine.$subtitleCues.combineLatest(time, engine.$isSubtitleActive)
            .map { cues, now, isOn in isOn ? cues.filter { $0.startTime <= now && now < $0.endTime } : [] }
            .removeDuplicates()
        cues.map { $0.filter { $0.text?.isEmpty == false } }.assign(to: &$texts)
        cues.map { $0.filter { $0.text == nil } }.assign(to: &$pictures)
        watching = SubtitleCaptionStyle.observeChanges { [weak self] style in
            Task { @MainActor in self?.style = style }
        }
    }

    var background: Color {
        let opacity = style.backgroundOpacity?.value ?? (style.backgroundColor == nil ? 0 : 1)
        return (style.backgroundColor?.value.color ?? .black).opacity(opacity)
    }

    func text(of cue: SubtitleCue) -> AttributedString {
        var whole = AttributedString()
        var runs: [SubtitleTextRun] = []
        if case .richText(let styled) = cue.body { runs = styled }
        if runs.isEmpty { whole = AttributedString(cue.text ?? "") }
        for run in runs {
            var part = AttributedString(run.text)
            if run.isItalic { part.inlinePresentationIntent = .emphasized }
            if run.isBold {
                part.inlinePresentationIntent = run.isItalic ? [.emphasized, .stronglyEmphasized] : .stronglyEmphasized
            }
            if run.isUnderlined { part.underlineStyle = .single }
            part.foregroundColor = color(run.color)
            whole += part
        }
        if runs.isEmpty { whole.foregroundColor = color(nil) }
        return whole
    }

    private func color(_ own: SubtitleColor?) -> Color {
        let color = style.textColor?.resolved(cue: own) ?? own
        return (color?.color ?? .white).opacity(style.textOpacity?.value ?? 1)
    }

    /// Picture subtitles are made for the whole disc picture, which can be taller than the video.
    func place(of image: SubtitleImage, in screen: CGSize) -> CGRect {
        let coded = CGSize(width: Double(engine.sourceVideoWidth), height: Double(engine.sourceVideoHeight))
        let whole = CGRect(origin: .zero, size: screen)
        guard coded.width > 0, coded.height > 0 else { return image.position.scaled(to: whole) }
        let shown = CGSize(width: coded.width * engine.sourceVideoPixelAspectRatio, height: coded.height)
        let scale = min(screen.width / shown.width, screen.height / shown.height)
        let video = CGSize(width: shown.width * scale, height: shown.height * scale)
        var canvas = video
        if image.canvasSize.width > 0, image.canvasSize.height > 0 {
            let aspect = image.canvasSize.width / image.canvasSize.height
            if aspect > shown.width / shown.height {
                // An old film without the black bars on the sides.
                canvas.width = video.height * aspect
            } else {
                canvas.height = coded.width / aspect * video.height / coded.height
            }
        }
        return image.position.scaled(
            to: CGRect(
                x: (screen.width - canvas.width) / 2, y: (screen.height - canvas.height) / 2, width: canvas.width,
                height: canvas.height))
    }
}

extension SubtitleCue {
    /// Some lines ask for the top, so they do not cover a name or a sign.
    fileprivate var isAtTop: Bool {
        if let position = placement?.position { return position.y < 0.4 }
        return placement?.alignment.map { (7...9).contains($0) } ?? false
    }
}

extension SubtitleColor {
    fileprivate var color: Color { Color(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255) }
}

extension CGRect {
    /// From parts of `whole`, 0 to 1, to its points.
    fileprivate func scaled(to whole: CGRect) -> CGRect {
        CGRect(
            x: whole.minX + minX * whole.width, y: whole.minY + minY * whole.height, width: width * whole.width,
            height: height * whole.height)
    }
}
