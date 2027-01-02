import BijouCore
import SwiftUI

/// Rows of posters: Home, Films and Series.
struct CatalogScreen: View {
    private struct Load: Hashable {
        let addons: [AddonAddress]
        let attempt: Int
    }

    private static let spacing: CGFloat = 40

    private let place: CatalogRow.Place
    private let library: AddonLibrary
    @Environment(WatchStore.self) private var watched
    @State private var store: CatalogStore
    @State private var attempt = 0
    @State private var router: Router
    @State private var home = HomeStore()
    /// The focus is not in the rows with posters.
    @State private var isAtTop = true
    /// Of everything above the rows with posters.
    @State private var topHeight: CGFloat = 0
    /// What the system keeps free for the bar.
    @State private var inset: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(place: CatalogRow.Place, library: AddonLibrary) {
        self.place = place
        self.library = library
        _store = State(initialValue: CatalogStore(place))
        var path = NavigationPath()
        // `-film tt0099785` or `-series tt0944947` at launch opens that title, for screenshots.
        if place == .home {
            for (key, kind) in [("film", TitleKind.film), ("series", .series)] {
                if let id = UserDefaults.standard.string(forKey: key) {
                    path.append(Title(id: id, kind: kind, name: ""))
                }
            }
        }
        // `-play tt0099785` opens the streams of that film.
        if place == .home, let id = UserDefaults.standard.string(forKey: "play") {
            path.append(Versions(playable: Self.test(id)))
        }
        if place == .home, let id = UserDefaults.standard.string(forKey: "next"), let first = Self.firstEpisode(id) {
            path.append(Versions(playable: first))
        }
        // `-pick tt0099785` lets Bijou pick one. `-length` is how long the film should be, in seconds.
        if place == .home, let id = UserDefaults.standard.string(forKey: "pick") {
            let length = UserDefaults.standard.double(forKey: "length")
            path.append(Self.test(id, length: length > 0 ? length : nil))
        }
        _router = State(initialValue: Router(path))
    }

    /// `-next tt0944947` opens the streams of its first episode.
    private static func firstEpisode(_ id: String) -> Playable? {
        let json = #"""
            {"meta":{"id":"\#(id)","type":"series","name":"Series","videos":[{"id":"\#(id):1:1","season":1,"episode":1}]}}
            """#
        guard let series = try? TitleDetails(json: Data(json.utf8)), let episode = series.seasons.first?.episodes.first
        else { return nil }
        let length = UserDefaults.standard.double(forKey: "length")
        return Playable(episode, of: series.title, length: length > 0 ? length : nil)
    }

    private static func test(_ id: String, length: Double? = nil) -> Playable {
        var film = Playable(film: Title(id: id, kind: .film, name: "Home Alone"), length: length)
        film.picture = URL(string: "https://images.metahub.space/background/medium/\(id)/img")
        return film
    }

    var body: some View {
        NavigationStack(path: $router.path) { content.titleDestinations(library) }
            .environment(router)
            .task(id: Load(addons: library.addresses, attempt: attempt)) { await store.load(from: library.addresses) }
            // The rows are new then, and the list is at the top again.
            .onChange(of: Load(addons: library.addresses, attempt: attempt)) { isAtTop = true }
            .saysReady("home", store.phase == .ready && (place != .home || home.shown != nil))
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
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Self.spacing) {
                        if place == .home {
                            HomeTop(
                                name: top.name, items: top.items, store: home, addons: library.addresses,
                                attempt: attempt, remove: watched.remove
                            ) {
                                guard !isAtTop else { return }
                                isAtTop = true
                                // All of it, and not only the row.
                                withAnimation(reduceMotion ? nil : .default) {
                                    scroll.scrollTo(HomeTop.id, anchor: .top)
                                }
                            }
                            .id(HomeTop.id)
                            // So its names are off the screen when the next row is at the top.
                            .padding(.bottom, 24)
                            .onGeometryChange(for: CGFloat.self, of: \.size.height) { topHeight = $0 }
                        } else if store.rows.isEmpty {
                            PosterRow(title: " ", titles: nil)
                        }
                        if store.rows.isEmpty { PosterRow(title: " ", titles: nil) }
                        ForEach(rows) { row in
                            PosterRow(title: row.title, titles: row.titles, startsFocused: startsInRows(row)) {
                                isAtTop = false
                            }
                        }
                    }
                }
                .scrollClipDisabled()
                #if DEBUG
                    // The bar would keep the focus.
                    .toolbar(UserDefaults.standard.bool(forKey: "scrolled") ? .hidden : .automatic, for: .tabBar)
                #endif
                .scrollTargetBehavior(PastTheTop(height: place == .home ? topHeight + Self.spacing : 0, inset: inset))
                .onGeometryChange(for: CGFloat.self, of: \.safeAreaInsets.top) { inset = $0 }
            }
            .background { if place == .home { HomePicture(shown: home.shown, isVisible: isAtTop) } }
            .plainBackground()
        }
    }

    /// `-scrolled YES` at launch selects the first poster, for screenshots.
    private func startsInRows(_ row: CatalogStore.Row) -> Bool {
        #if DEBUG
            return UserDefaults.standard.bool(forKey: "scrolled") && row.id == rows.first?.id
        #else
            return false
        #endif
    }

    /// What the user has not finished, or else the first row.
    private var top: (name: String, items: [TopItem]?) {
        let unfinished = watched.history.unfinished
        if !unfinished.isEmpty {
            return ("Continue Watching", unfinished.map { TopItem(title: $0.playable.title, entry: $0) })
        }
        return (store.rows.first?.title ?? " ", store.rows.first?.titles?.map { TopItem(title: $0) })
    }

    /// Without the one that is at the top already.
    private var rows: [CatalogStore.Row] {
        place == .home && watched.history.unfinished.isEmpty ? Array(store.rows.dropFirst()) : store.rows
    }
}

/// Home stops at the top or after it, and never halfway with a title cut off.
private struct PastTheTop: ScrollTargetBehavior {
    let height: CGFloat
    let inset: CGFloat
    /// Between the edge of the screen and the title of the row. More would show the row above it.
    private static let margin: CGFloat = 50

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let end = height + max(inset - Self.margin, 0)
        // A little is still the top. Just after the end, the title of the first row would be cut off.
        guard height > 0, target.rect.minY > height * 0.15, target.rect.minY < end + 60 else { return }
        target.rect.origin.y = end
    }
}

struct PosterRow: View {
    let title: String
    let titles: [Title]?
    /// Only for screenshots.
    var startsFocused = false
    /// The focus came to this row.
    var onFocus: () -> Void = {}
    @FocusState private var focused: Title.ID?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 48) {
                    if let titles {
                        ForEach(titles) { PosterCard(title: $0).focused($focused, equals: $0.id) }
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
        .onChange(of: focused) { _, id in if id != nil { onFocus() } }
        #if DEBUG
            .task(id: startsFocused ? titles?.first?.id : nil) {
                guard startsFocused, titles?.isEmpty == false else { return }
                try? await Task.sleep(for: .seconds(2))
                focused = titles?.first?.id
                try? await Task.sleep(for: .seconds(1))
                if !Task.isCancelled { print("READY scrolled") }
            }
        #endif
    }
}
