import UIKit

/// Posters, ready to draw. Kept in memory for scrolling and on disk for the next start; tvOS may clear both.
@MainActor
enum PosterImages {
    private static let memory: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.countLimit = 150
        return cache
    }()

    private static let session: URLSession = {
        let settings = URLSessionConfiguration.default
        settings.urlCache = URLCache(
            memoryCapacity: 0, diskCapacity: 200_000_000, directory: .cachesDirectory.appending(path: "Posters"))
        settings.timeoutIntervalForRequest = 15
        return URLSession(configuration: settings)
    }()

    static func cached(_ url: URL) -> UIImage? { memory.object(forKey: url as NSURL) }

    static func load(_ url: URL) async -> UIImage? {
        if let image = cached(url) { return image }
        guard let (data, response) = try? await session.data(from: url),
            (response as? HTTPURLResponse)?.statusCode == 200,
            let image = await UIImage(data: data)?.byPreparingForDisplay()
        else { return nil }
        memory.setObject(image, forKey: url as NSURL)
        return image
    }
}
