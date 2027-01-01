import BijouCore
import Foundation
import Network

/// A tiny web server on the home network, only for the pairing page. BijouCore decides what each request gets.
@MainActor
final class PairingServer {
    private var listener: NWListener?
    private var pairing = Pairing(now: .now)
    private var onLink: (AddonAddress) -> Void = { _ in }

    /// Starts with a new code, and returns the address for the phone. Nothing if there is no network.
    func start(onLink: @escaping (AddonAddress) -> Void) async -> URL? {
        stop()
        pairing = Pairing(now: .now)
        self.onLink = onLink
        guard let host = Self.localAddress(), let listener = try? NWListener(using: .tcp) else { return nil }
        self.listener = listener
        listener.newConnectionHandler = { [weak self] connection in
            MainActor.assumeIsolated { self?.accept(connection) }
        }
        let port: UInt16? = await withCheckedContinuation { continuation in
            let answer = Once(continuation)
            listener.stateUpdateHandler = { [weak listener] state in
                MainActor.assumeIsolated {
                    switch state {
                    case .ready: answer.resume(listener?.port?.rawValue)
                    case .failed, .cancelled, .waiting: answer.resume(nil)
                    default: break
                    }
                }
            }
            listener.start(queue: .main)
        }
        guard let port, self.listener === listener else {
            listener.cancel()
            return nil
        }
        return URL(string: "http://\(host):\(port)/\(pairing.code)")
    }

    func stop() {
        listener?.cancel()
        listener = nil
        onLink = { _ in }  // for connections that are still open
    }

    private func accept(_ connection: NWConnection) {
        connection.start(queue: .main)
        receive(on: connection, soFar: Data())
        // Nobody may keep a connection open.
        Task {
            try? await Task.sleep(for: .seconds(15))
            connection.cancel()
        }
    }

    private func receive(on connection: NWConnection, soFar: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16 * 1024) { [weak self] data, _, isDone, error in
            MainActor.assumeIsolated {
                guard let self else { return connection.cancel() }
                let all = soFar + (data ?? Data())
                switch HTTPRequest.parse(all) {
                case .complete(let request):
                    self.answer(request, on: connection)
                case .incomplete where !isDone && error == nil:
                    self.receive(on: connection, soFar: all)
                case .incomplete, .invalid:
                    connection.cancel()
                }
            }
        }
    }

    private func answer(_ request: HTTPRequest, on connection: NWConnection) {
        let answer = pairing.answer(request, now: .now)
        connection.send(
            content: PairingPage.response(to: answer), contentContext: .finalMessage, isComplete: true,
            completion: .contentProcessed { _ in connection.cancel() })
        if case .received(let address) = answer { onLink(address) }
    }

    /// The Apple TV's address on the home network.
    private static func localAddress() -> String? {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0 else { return nil }
        defer { freeifaddrs(first) }
        var found: [String: String] = [:]
        var next = first
        while let entry = next {
            let interface = entry.pointee
            next = interface.ifa_next
            guard let address = interface.ifa_addr,
                address.pointee.sa_family == UInt8(AF_INET),
                interface.ifa_flags & UInt32(IFF_UP | IFF_RUNNING) == UInt32(IFF_UP | IFF_RUNNING)
            else { continue }
            var text = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let length = socklen_t(address.pointee.sa_len)
            guard
                getnameinfo(address, length, &text, socklen_t(text.count), nil, 0, NI_NUMERICHOST) == 0
            else { continue }
            let host = String(decoding: text.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
            if !host.hasPrefix("169.254.") { found[String(cString: interface.ifa_name)] = host }
        }
        // en0 and en1 are Ethernet and Wi-Fi.
        return found.filter { $0.key.hasPrefix("en") }.min { $0.key < $1.key }?.value
    }
}

/// A continuation may only be resumed once, but a listener keeps reporting states.
@MainActor
private final class Once {
    private var continuation: CheckedContinuation<UInt16?, Never>?
    init(_ continuation: CheckedContinuation<UInt16?, Never>) { self.continuation = continuation }

    func resume(_ value: UInt16?) {
        continuation?.resume(returning: value)
        continuation = nil
    }
}
