import BijouCore
import Foundation

enum Fetch {
    static func data(_ url: URL, timeout: TimeInterval = 10) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: timeout))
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

    static func titles(_ url: URL) async throws -> [Title] {
        try Title.list(json: await data(url))
    }
}
