import AetherEngine
import Combine
import PlayerRules
import SwiftUI
import os

/// The small pictures while looking for a spot. They only come from what the engine has already, so the film goes first:
/// it reads extra pictures only while the connection has nothing else to do, and keeps at most 160 MB of them.
@MainActor
final class Previews: ObservableObject {
    /// The nearest one there is. Nothing if there is none yet.
    @Published private(set) var picture: CGImage?
    /// Dolby Vision without a normal picture inside can only be drawn by tvOS itself, in `view`.
    @Published private(set) var isDrawn = false
    private(set) lazy var view = AetherScrubPreviewView()

    private static let width = 640
    private let engine: AetherEngine
    /// For this film only. About 35 pictures.
    private var shelf = PreviewShelf<CGImage>(limit: 32 * 1024 * 1024)
    private var wanted: Double?
    private var spot = 0.0
    private var working: Task<Void, Never>?
    private var sharpening: OSAllocatedUnfairLock<Bool>?
    private var isOpen = false

    init(_ engine: AetherEngine) { self.engine = engine }

    /// - Parameter mayRead: Not on a slow connection. What is there already is always fine.
    func show(_ time: Double, mayRead: Bool) {
        isOpen = true
        spot = time
        showNearest()
        // A newer spot is more important than a sharper picture of the old one.
        sharpening?.withLock { $0 = true }
        guard mayRead || !engine.scrubPreviewDrawsInView else { return }
        wanted = time
        guard working == nil else { return }
        working = Task {
            while !Task.isCancelled, let time = wanted {
                wanted = nil
                await make(time)
                guard wanted == nil, !Task.isCancelled else { continue }
                // The finger rests, so the exact picture is worth it.
                try? await Task.sleep(for: .milliseconds(200))
                if wanted == nil, !Task.isCancelled { await sharpen(time) }
            }
            if !Task.isCancelled { working = nil }
        }
    }

    func close() {
        guard isOpen else { return }
        isOpen = false
        working?.cancel()
        working = nil
        wanted = nil
        sharpening?.withLock { $0 = true }
        picture = nil
        if isDrawn {
            isDrawn = false
            view.clear()
        }
        Task { await engine.releaseScrubPreviewDecoders() }
    }

    private func make(_ time: Double) async {
        if engine.scrubPreviewDrawsInView {
            let isThere = await engine.showScrubPreview(atSeconds: time, in: view) != nil
            if isThere, isOpen { isDrawn = true }
        } else if engine.supportsCacheBackedStills {
            add(
                await engine.scrubPreviewFrame(
                    atSeconds: time, refined: false, maxWidth: Self.width, isCancelled: { false }))
        }
    }

    private func sharpen(_ time: Double) async {
        guard !engine.scrubPreviewDrawsInView, engine.supportsCacheBackedStills else { return }
        let stop = OSAllocatedUnfairLock(initialState: false)
        sharpening = stop
        add(
            await engine.scrubPreviewFrame(
                atSeconds: time, refined: true, maxWidth: Self.width, isCancelled: { stop.withLock { $0 } }))
        sharpening = nil
    }

    private func add(_ frame: ScrubFrame?) {
        guard let frame else { return }
        shelf.add(frame.image, at: frame.actualSeconds, bytes: frame.image.bytesPerRow * frame.image.height)
        showNearest()
    }

    private func showNearest() {
        guard isOpen else { return }
        let nearest = shelf.nearest(to: spot)
        if nearest !== picture { picture = nearest }
    }
}

/// The view in which tvOS draws the preview.
struct DrawnPreview: UIViewRepresentable {
    let view: AetherScrubPreviewView
    func makeUIView(context: Context) -> AetherScrubPreviewView { view }
    func updateUIView(_ view: AetherScrubPreviewView, context: Context) {}
}
