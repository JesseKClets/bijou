import BijouCore
import Observation
import UIKit

/// The big picture on Home and the text on it.
@MainActor @Observable
final class HomeStore {
    struct Shown {
        let title: Title
        /// Nothing if no add-on knows more.
        let details: TitleDetails?
        /// Nothing means plain dark.
        let image: UIImage?
    }

    /// How long a title has to be selected, so scrolling past does not show every picture.
    private static let patience = Duration.milliseconds(150)
    static let width: CGFloat = 1920

    private(set) var shown: Shown?
    @ObservationIgnored private var loads: [Title: Task<TitleDetails?, Never>] = [:]
    @ObservationIgnored private var selecting: Task<Void, Never>?
    @ObservationIgnored private var wanted: Title?
    @ObservationIgnored private var addons: [AddonAddress] = []

    /// Asks the add-ons once. Only an answer is kept, so a failure is tried again later.
    func details(of title: Title, from addons: [AddonAddress]) async -> TitleDetails? {
        // Other add-ons can know other things.
        if addons != self.addons { (self.addons, loads, wanted) = (addons, [:], nil) }
        if let load = loads[title] { return await load.value }
        let load = Task { try? await Fetch.details(title.kind, title.id, from: addons) }
        loads[title] = load
        let details = await load.value
        if details == nil, loads[title] == load { loads[title] = nil }
        return details
    }

    /// - Parameter neighbors: Probably the next ones, loaded after this one.
    func select(_ title: Title, neighbors: [Title], from addons: [AddonAddress]) {
        // Again if something was missing last time.
        let isComplete = shown?.title != title || shown?.image != nil
        guard wanted != title || !isComplete || addons != self.addons else { return }
        wanted = title
        selecting?.cancel()
        selecting = Task {
            if shown != nil { try? await Task.sleep(for: Self.patience) }
            guard !Task.isCancelled else { return }
            let details = await details(of: title, from: addons)
            guard !Task.isCancelled else { return }
            let image = await picture(details)
            guard !Task.isCancelled else { return }
            shown = Shown(title: title, details: details, image: image)
            for neighbor in neighbors {
                _ = await picture(await self.details(of: neighbor, from: addons))
                guard !Task.isCancelled else { return }
            }
        }
    }

    private func picture(_ details: TitleDetails?) async -> UIImage? {
        guard let url = details?.background else { return nil }
        return await PosterImages.load(url, width: Self.width)
    }
}
