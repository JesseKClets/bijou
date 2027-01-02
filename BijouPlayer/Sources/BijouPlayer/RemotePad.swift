import Foundation
import GameController

/// Where the finger is on the remote. Presses come from UIKit, because they also work with other remotes.
@MainActor
final class RemotePad {
    /// From -1 to 1, with the middle at 0, 0. Exactly the middle means that the finger left.
    var onMove: (Double, Double, Double) -> Void = { _, _, _ in }
    /// The system can show one remote as two. The one that began counts until the finger leaves.
    private var owner: ObjectIdentifier?
    private var connecting: NSObjectProtocol?

    func start() {
        GCController.controllers().forEach(listen)
        guard connecting == nil else { return }
        connecting = NotificationCenter.default.addObserver(
            forName: .GCControllerDidConnect, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { GCController.controllers().forEach { self?.listen(to: $0) } }
        }
    }

    func stop() {
        if let connecting { NotificationCenter.default.removeObserver(connecting) }
        connecting = nil
        for controller in GCController.controllers() { controller.microGamepad?.dpad.valueChangedHandler = nil }
    }

    private func listen(to controller: GCController) {
        guard let pad = controller.microGamepad else { return }
        // The real place of the finger, and not how far it is from where it began.
        pad.reportsAbsoluteDpadValues = true
        pad.allowsRotation = false
        let id = ObjectIdentifier(controller)
        // On the main queue, unless someone changes `handlerQueue`.
        pad.dpad.valueChangedHandler = { [weak self] _, x, y in
            MainActor.assumeIsolated { self?.move(id, Double(x), Double(y)) }
        }
    }

    private func move(_ id: ObjectIdentifier, _ x: Double, _ y: Double) {
        guard owner == nil || owner == id else { return }
        owner = x == 0 && y == 0 ? nil : id
        onMove(x, y, ProcessInfo.processInfo.systemUptime)
    }
}
