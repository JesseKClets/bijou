import Foundation
import GameController

/// Where the finger is on the remote. Presses come from UIKit, because they also work with other remotes.
@MainActor
final class RemotePad {
    /// From -1 to 1, with the middle at 0, 0. Exactly the middle means that the finger left.
    var onMove: (Double, Double, Double) -> Void = { _, _, _ in }
    /// The system can show one remote as two. The one that began counts until the finger leaves.
    private var owner: ObjectIdentifier?
    private var watching: [any NSObjectProtocol] = []

    func start() {
        GCController.controllers().forEach(listen)
        guard watching.isEmpty else { return }
        watching = [Notification.Name.GCControllerDidConnect, .GCControllerDidDisconnect].map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
    }

    func stop() {
        watching.forEach(NotificationCenter.default.removeObserver)
        watching = []
        lift()
        for controller in GCController.controllers() { controller.microGamepad?.dpad.valueChangedHandler = nil }
    }

    private func refresh() {
        let controllers = GCController.controllers()
        controllers.forEach(listen)
        // A remote that went away never says that the finger left.
        if let owner, !controllers.contains(where: { ObjectIdentifier($0) == owner }) { lift() }
    }

    private func lift() {
        guard owner != nil else { return }
        owner = nil
        onMove(0, 0, ProcessInfo.processInfo.systemUptime)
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
