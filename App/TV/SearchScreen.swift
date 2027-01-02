import BijouCore
import SwiftUI

/// Apple's own search screen, so dictation and the keyboard of an iPhone work.
struct SearchScreen: View {
    private struct Search: Hashable {
        let text: String
        let addons: [AddonAddress]
        let attempt: Int
    }

    private static let margin: CGFloat = 30

    let library: AddonLibrary
    @State private var store = SearchStore()
    /// `-search home` at launch fills this in, for screenshots.
    @State private var text = UserDefaults.standard.string(forKey: "search") ?? ""
    @State private var attempt = 0
    @State private var router = Router()
    @State private var isBesideKeyboard = false

    var body: some View {
        NavigationStack(path: $router.path) {
            content
                .plainBackground()
                .searchable(text: $text, prompt: "Films and series")
                .autocorrectionDisabled()
                .titleDestinations(library)
        }
        .environment(router)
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
                // Room for the selected poster, which is larger.
                .padding(.horizontal, Self.margin).padding(.vertical, 20)
            }
            #if DEBUG
                // `-scrolled YES` at launch shows the end, for screenshots.
                .defaultScrollAnchor(UserDefaults.standard.bool(forKey: "scrolled") ? .bottom : .top)
            #endif
            .scrollClipDisabled()
            // The keyboard is on the left or above this, which depends on the remote. On the left it stays there, so
            // nothing may slide over it or under the top bar. Above, it scrolls away with the rest.
            .onGeometryChange(for: Bool.self) {
                $0.frame(in: .global).minX > 300
            } action: {
                isBesideKeyboard = $0
            }
            .mask {
                Rectangle().padding(.top, isBesideKeyboard ? 0 : -2000).padding(.leading, isBesideKeyboard ? 0 : -2000)
                    .padding([.trailing, .bottom], -2000)
            }
            .padding(.leading, -Self.margin)
        }
    }
}
