import BijouCore
import SwiftUI

/// Apple's own search screen, so dictation and the keyboard of an iPhone work.
struct SearchScreen: View {
    private struct Search: Hashable {
        let text: String
        let addons: [AddonAddress]
        let attempt: Int
    }

    let library: AddonLibrary
    @State private var store = SearchStore()
    /// `-search home` at launch fills this in, for screenshots.
    @State private var text = UserDefaults.standard.string(forKey: "search") ?? ""
    @State private var attempt = 0

    var body: some View {
        NavigationStack {
            content
                .searchable(text: $text, prompt: "Films and series")
                .autocorrectionDisabled()
                .navigationDestination(for: Title.self) { TitleScreen(title: $0, library: library) }
                .navigationDestination(for: Playable.self) { StreamScreen(playable: $0, library: library) }
        }
        .task(id: Search(text: text, addons: library.addresses, attempt: attempt)) {
            await store.search(text, in: library.addresses)
        }
        .saysReady("search", store.phase == .found)
    }

    @ViewBuilder private var content: some View {
        switch store.phase {
        case .nothing(let searched):
            ContentUnavailableView.search(text: searched)
        case .failed:
            ContentUnavailableView {
                Label("Can't search", systemImage: "wifi.exclamationmark")
            } description: {
                Text("Check the internet connection of your Apple TV.")
            } actions: {
                Button("Try Again") { attempt += 1 }
            }
        case .searching where store.results.isEmpty:
            ProgressView()
        case .idle, .searching, .found:
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 40) {
                    if !store.results.films.isEmpty { PosterRow(title: "Films", titles: store.results.films) }
                    if !store.results.series.isEmpty { PosterRow(title: "Series", titles: store.results.series) }
                }
            }
            .scrollClipDisabled()
        }
    }
}
