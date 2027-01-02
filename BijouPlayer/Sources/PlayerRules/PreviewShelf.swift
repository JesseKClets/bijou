/// The preview pictures of one film, up to a limit. Gives the nearest one, so nobody waits for the right one.
public struct PreviewShelf<Picture> {
    private struct Item {
        let time: Double
        let bytes: Int
        let picture: Picture
    }

    private let limit: Int
    /// In the order of the film.
    private var items: [Item] = []
    public private(set) var bytes = 0

    /// - Parameter limit: In bytes.
    public init(limit: Int) { self.limit = limit }

    public var count: Int { items.count }

    /// What is furthest from the new one goes first when it is full.
    public mutating func add(_ picture: Picture, at time: Double, bytes size: Int) {
        guard time.isFinite, size >= 0, size <= limit else { return }
        let index = place(of: time)
        if index < items.count, items[index].time == time {
            bytes -= items.remove(at: index).bytes
        }
        items.insert(Item(time: time, bytes: size, picture: picture), at: index)
        bytes += size
        while bytes > limit, let first = items.first, let last = items.last {
            bytes -= (time - first.time > last.time - time ? items.removeFirst() : items.removeLast()).bytes
        }
    }

    public func nearest(to time: Double) -> Picture? {
        guard time.isFinite else { return nil }
        let index = place(of: time)
        let around = [index - 1, index].filter(items.indices.contains)
        return around.min { abs(items[$0].time - time) < abs(items[$1].time - time) }.map { items[$0].picture }
    }

    public mutating func clear() { (items, bytes) = ([], 0) }

    /// The first one that is not earlier.
    private func place(of time: Double) -> Int {
        var (low, high) = (0, items.count)
        while low < high {
            let middle = (low + high) / 2
            if items[middle].time < time { low = middle + 1 } else { high = middle }
        }
        return low
    }
}
