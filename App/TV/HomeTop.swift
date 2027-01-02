import BijouCore
import SwiftUI

/// Something in the wide row at the top of Home.
struct TopItem: Identifiable {
    let title: Title
    /// Nothing if the user has not started it.
    var entry: WatchHistory.Entry?
    var id: Title.ID { title.id }
}

/// The selected film behind everything on Home, dark on the left and at the bottom.
struct HomePicture: View {
    let shown: HomeStore.Shown?
    let isVisible: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            // On top of the black, so a picture with another shape does not make the screen larger.
            Color.black.overlay {
                ZStack {
                    if let shown, let image = shown.image {
                        // The old one goes at once, so it is never behind the text of the new one.
                        FadingIn(image: image).id(shown.title.id)
                    }
                }
            }
            .clipped()
            TextShade()
        }
        .opacity(isVisible ? 1 : 0)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: isVisible)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

private struct FadingIn: View {
    let image: UIImage
    @State private var isShown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(uiImage: image).resizable().scaledToFill()
            .opacity(isShown ? 1 : 0)
            .onAppear { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { isShown = true } }
    }
}

/// The text on the picture, and the wide row under it.
struct HomeTop: View {
    static let id = "top"
    private static let text: CGFloat = 430

    let name: String
    /// Nothing while it loads.
    let items: [TopItem]?
    let store: HomeStore
    let addons: [AddonAddress]
    /// Counts up when the user tries again.
    let attempt: Int
    let remove: (Title.ID) -> Void
    /// The focus came to this row.
    let onFocus: () -> Void
    @FocusState private var focused: TopItem.ID?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            heading.frame(height: Self.text, alignment: .bottomLeading)
            Text(name).font(.headline).accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 40) {
                    if let items {
                        ForEach(items) { item in
                            WideCard(item: item, store: store, addons: addons, attempt: attempt) {
                                remove(item.title.id)
                            }
                            .focused($focused, equals: item.id)
                        }
                    } else {
                        // Same size as the real thing, so nothing jumps.
                        ForEach(0..<5, id: \.self) { _ in WideCard.placeholder }.accessibilityHidden(true)
                    }
                }
            }
            .scrollClipDisabled()
            .scrollDisabled(items == nil)
            .frame(height: WideCard.height + 50, alignment: .top)
        }
        .focusSection()
        .onChange(of: focused) { _, id in
            guard let id, let items, let index = items.firstIndex(where: { $0.id == id }) else { return }
            select(items, index)
            onFocus()
        }
        // Until the user selects something, and again when that one is gone.
        .onChange(of: Load(ids: items?.map(\.id), addons: addons, attempt: attempt), initial: true) { old, new in
            guard let items, !items.isEmpty else { return }
            let current = items.firstIndex { $0.id == store.shown?.title.id }
            let isSame = old.addons == new.addons && old.attempt == new.attempt
            // The same one can stay, unless there is a reason to load it again.
            if focused == nil || !isSame { select(items, current ?? 0) }
        }
    }

    private struct Load: Hashable {
        let ids: [Title.ID]?
        let addons: [AddonAddress]
        let attempt: Int
    }

    @ViewBuilder private var heading: some View {
        if let shown = store.shown {
            let entry = items?.first { $0.id == shown.title.id }?.entry
            let now = [entry?.playable.episode, entry?.left].compactMap { $0 }
            Heading(
                name: shown.title.name, facts: now.isEmpty ? shown.details?.facts ?? [] : now,
                description: shown.details?.description, isSeries: true, lines: 2
            )
            // All of it changes at once.
            .transaction { $0.animation = nil }
        }
    }

    private func select(_ items: [TopItem], _ index: Int) {
        let neighbors = [index + 1, index - 1].filter(items.indices.contains).map { items[$0].title }
        store.select(items[index].title, neighbors: neighbors, from: addons)
    }
}

/// A wide picture with the name under it.
private struct WideCard: View {
    static let width: CGFloat = 400
    static let height: CGFloat = 225

    let item: TopItem
    let store: HomeStore
    let addons: [AddonAddress]
    let attempt: Int
    let remove: () -> Void
    @State private var details: TitleDetails?

    private struct Load: Hashable {
        let addons: [AddonAddress]
        let attempt: Int
    }

    static var placeholder: some View {
        RoundedRectangle(cornerRadius: 12).fill(.quaternary).frame(width: width, height: height)
    }

    var body: some View {
        if let entry = item.entry {
            let playable = playable(entry)
            NavigationLink(value: playable) { label(progress: entry.progress) }
                .buttonStyle(.borderless)
                .contextMenu {
                    OtherVersionsButton(playable: playable)
                    Button("Remove", systemImage: "trash", role: .destructive, action: remove)
                }
                .accessibilityLabel(entry.playable.name)
                .accessibilityValue("\(Int(entry.progress * 100)) percent watched")
        } else {
            NavigationLink(value: item.title) { label(progress: nil) }
                .buttonStyle(.borderless)
                .accessibilityLabel(item.title.name)
        }
    }

    private func playable(_ entry: WatchHistory.Entry) -> Playable {
        var playable = entry.playable
        playable.picture = details?.background
        return playable
    }

    @ViewBuilder private func label(progress: Double?) -> some View {
        WebImage(url: details?.background, width: Self.width * 2) { Rectangle().fill(.quaternary) }
            .frame(width: Self.width, height: Self.height)
            .overlay(alignment: .bottom) { if let progress { WatchedBar(progress: progress) } }
            .clipShape(.rect(cornerRadius: 12))
            .hoverEffect(.highlight)
            .task(id: Load(addons: addons, attempt: attempt)) {
                if let found = await store.details(of: item.title, from: addons) { details = found }
            }
        Text(item.title.name).font(.caption).lineLimit(1).frame(width: Self.width, alignment: .leading)
    }
}
