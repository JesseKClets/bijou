import BijouCore
import Foundation

enum Fetch {
    /// Answers can hold keys and links that expire, so they never go to disk or come from a cache.
    private static let session: URLSession = {
        URLCache.shared.removeAllCachedResponses()  // versions up to 0.0.5 did use it
        let settings = URLSessionConfiguration.ephemeral
        settings.urlCache = nil
        return URLSession(configuration: settings)
    }()

    static func data(_ url: URL, timeout: TimeInterval = 10) async throws -> Data {
        let (data, response) = try await session.data(for: URLRequest(url: url, timeoutInterval: timeout))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    static func manifest(_ address: AddonAddress) async throws -> Manifest {
        try Manifest(json: await data(address.url))
    }

    /// The first add-on that knows the title answers.
    static func details(_ kind: TitleKind, _ id: String, from addons: [AddonAddress]) async throws -> TitleDetails {
        for address in addons {
            guard let manifest = try? await manifest(address), manifest.offers("meta", type: kind.rawValue, id: id),
                let url = address.request("meta", type: kind.rawValue, id: id),
                let details = try? TitleDetails(json: await data(url))
            else { continue }
            return details
        }
        throw URLError(.resourceUnavailable)
    }

    /// Add-ons search many places for this, so they get more time.
    static func streams(_ playable: Playable, from address: AddonAddress) async throws -> StreamList {
        guard let url = address.request("stream", type: playable.kind.rawValue, id: playable.id) else {
            throw URLError(.badURL)
        }
        return try StreamList(json: await data(url, timeout: 30))
    }

    /// Everything that all these add-ons have. One that does not answer is left out.
    static func subtitles(_ playable: Playable, from addresses: [AddonAddress]) async -> [SubtitleFile] {
        await withTaskGroup(of: (Int, [SubtitleFile]).self) { group in
            for (place, address) in addresses.enumerated() {
                group.addTask {
                    guard let manifest = try? await manifest(address),
                        manifest.offers("subtitles", type: playable.kind.rawValue, id: playable.id),
                        let url = address.request("subtitles", type: playable.kind.rawValue, id: playable.id),
                        let files = try? SubtitleFile.list(json: await data(url, timeout: 20))
                    else { return (place, []) }
                    return (place, files)
                }
            }
            var found: [Int: [SubtitleFile]] = [:]
            for await (place, files) in group { found[place] = files }
            return found.sorted { $0.key < $1.key }.flatMap(\.value)
        }
    }

    static func titles(_ url: URL) async throws -> [Title] {
        try Title.list(json: await data(url))
    }
}
