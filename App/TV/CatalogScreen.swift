import BijouCore
import SwiftUI

/// Rows of posters: Home, Films and Series.
struct CatalogScreen: View {
    @State private var store: CatalogStore
    @State private var attempt = 0

    init(place: CatalogRow.Place) { _store = State(initialValue: CatalogStore(place)) }

    var body: some View {
        NavigationStack {
            content
                .navigationDestination(for: Title.self) { title in
                    ContentUnavailableView(
                        title.name, systemImage: title.kind == .film ? "film" : "tv",
                        description: Text("Title pages come in the next version."))
                }
        }
        .task(id: attempt) { await store.load() }
    }

    @ViewBuilder private var content: some View {
        if store.phase == .failed {
            ContentUnavailableView {
                Label("Can't load titles", systemImage: "wifi.exclamationmark")
            } description: {
                Text("Check the internet connection of your Apple TV.")
            } actions: {
                Button("Try Again") { attempt += 1 }
            }
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 40) {
                    if store.rows.isEmpty {
                        PosterRow(title: " ", titles: nil)
                        PosterRow(title: " ", titles: nil)
                    }
                    ForEach(store.rows) { PosterRow(title: $0.title, titles: $0.titles) }
                }
            }
            .scrollClipDisabled()
        }
    }
}

private struct PosterRow: View {
    let title: String
    let titles: [Title]?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 48) {
                    if let titles {
                        ForEach(titles) { PosterCard(title: $0) }
                    } else {
                        // Same size as the real thing, so nothing jumps.
                        ForEach(0..<6, id: \.self) { _ in PosterPlaceholder() }
                            .padding(.bottom, PosterSize.caption)
                            .accessibilityHidden(true)
                    }
                }
            }
            .scrollClipDisabled()
            .scrollDisabled(titles == nil)
        }
        .focusSection()
    }
}
