import BijouCore
import Foundation

enum Fetch {
    static func data(_ url: URL) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 10))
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

    static func titles(_ url: URL) async throws -> [Title] {
        try Title.list(json: await data(url))
    }
}
