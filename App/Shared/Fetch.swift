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

    static func titles(_ url: URL) async throws -> [Title] {
        try Title.list(json: await data(url))
    }
}
