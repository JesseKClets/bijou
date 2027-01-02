import BijouCore
import Foundation
import os

/// Measures the speed of the server that a stream comes from, by loading the start of it. Nothing is kept.
final class SpeedProbe: NSObject, URLSessionDataDelegate, Sendable {
    /// Everything together, also finding the server.
    static let limit = Duration.seconds(3)
    /// Enough to know that a connection is fast.
    private static let enough: Int64 = 150_000_000

    private struct Count {
        var bytes: Int64 = 0
        var meter = SpeedMeter(span: 1)
    }
    private let count = OSAllocatedUnfairLock(initialState: Count())

    /// In bits per second, or nothing if it could not be measured.
    static func measure(_ stream: MediaStream) async -> Double? {
        let probe = SpeedProbe()
        let settings = URLSessionConfiguration.ephemeral
        settings.urlCache = nil
        let session = URLSession(configuration: settings, delegate: probe, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: stream.url, timeoutInterval: 3)
        for (name, value) in stream.headers { request.setValue(value, forHTTPHeaderField: name) }
        request.setValue("bytes=0-", forHTTPHeaderField: "Range")
        let task = session.dataTask(with: request)
        task.resume()
        let start = ContinuousClock.now
        while !Task.isCancelled, task.state == .running, ContinuousClock.now - start < limit {
            try? await Task.sleep(for: .milliseconds(50))
        }
        return probe.count.withLock { $0.meter.speed }
    }

    func urlSession(
        _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse
    ) async -> URLSession.ResponseDisposition {
        // An error page says nothing about the speed.
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        return [200, 206].contains(status) ? .allow : .cancel
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        let now = ProcessInfo.processInfo.systemUptime
        let isEnough = count.withLock {
            $0.bytes += Int64(data.count)
            $0.meter.add(bytes: $0.bytes, at: now)
            return $0.bytes > Self.enough && $0.meter.speed != nil
        }
        if isEnough { dataTask.cancel() }
    }
}
