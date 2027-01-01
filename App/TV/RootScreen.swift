import BijouCore
import SwiftUI

/// The top bar.
struct RootScreen: View {
    enum Tab: String { case home, films, series, search, settings }

    @ObservedObject var player: Player
    let library: AddonLibrary
    /// `-tab settings` at launch opens another tab, for screenshots.
    @State private var tab = Tab(rawValue: UserDefaults.standard.string(forKey: "tab") ?? "") ?? .home

    var body: some View {
        TabView(selection: $tab) {
            CatalogScreen(place: .home, library: library).tabItem { Text("Home") }.tag(Tab.home)
            CatalogScreen(place: .films, library: library).tabItem { Text("Films") }.tag(Tab.films)
            CatalogScreen(place: .series, library: library).tabItem { Text("Series") }.tag(Tab.series)
            ContentUnavailableView(
                "Search", systemImage: "magnifyingglass", description: Text("Coming in a later version.")
            )
            .tabItem { Image(systemName: "magnifyingglass").accessibilityLabel("Search") }
            .tag(Tab.search)
            SettingsScreen(player: player, library: library).tabItem { Text("Settings") }.tag(Tab.settings)
        }
    }
}
let broken: Int = "on purpose"
