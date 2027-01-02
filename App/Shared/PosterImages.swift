import UIKit

/// Posters, ready to draw. Kept in memory for scrolling and on disk for the next start; tvOS may clear both.
@MainActor
enum PosterImages {
    private static let memory: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.totalCostLimit = 250_000_000  // bytes, because a big picture takes as much as ten posters
        return cache
    }()

    private static let session: URLSession = {
        let settings = URLSessionConfiguration.default
        settings.urlCache = URLCache(
            memoryCapacity: 0, diskCapacity: 200_000_000, directory: .cachesDirectory.appending(path: "Posters"))
        settings.timeoutIntervalForRequest = 15
        return URLSession(configuration: settings)
    }()

    private static func key(_ url: URL, _ width: CGFloat?) -> NSURL {
        guard let width, let sized = URL(string: "\(url.absoluteString)#\(Int(width))") else { return url as NSURL }
        return sized as NSURL
    }

    static func cached(_ url: URL, width: CGFloat? = nil) -> UIImage? { memory.object(forKey: key(url, width)) }

    /// - Parameter width: The most pixels it needs. Nothing keeps the size of the file.
    static func load(_ url: URL, width: CGFloat? = nil) async -> UIImage? {
        if let image = cached(url, width: width) { return image }
        guard let (data, response) = try? await session.data(from: url),
            (response as? HTTPURLResponse)?.statusCode == 200, let file = UIImage(data: data)
        else { return nil }
        let pixels = file.size.width * file.scale
        let ready: UIImage? =
            if let width, pixels > width {
                await file.byPreparingThumbnail(
                    ofSize: CGSize(width: width, height: file.size.height * file.scale * width / pixels))
            } else {
                await file.byPreparingForDisplay()
            }
        guard let ready else { return nil }
        let size = ready.size.width * ready.size.height * ready.scale * ready.scale
        memory.setObject(ready, forKey: key(url, width), cost: Int(size) * 4)
        return ready
    }
}
