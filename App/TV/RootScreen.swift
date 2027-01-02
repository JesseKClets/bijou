import BijouCore
import BijouPlayer
import SwiftUI

/// The top bar.
struct RootScreen: View {
    enum Tab: String { case home, films, series, search, settings }

    @ObservedObject var player: Player
    let library: AddonLibrary
    /// `-tab settings` at launch opens another tab, for screenshots.
    @Environment(PickStore.self) private var picks
    @State private var tab = Tab(rawValue: UserDefaults.standard.string(forKey: "tab") ?? "") ?? .home

    var body: some View {
        TabView(selection: $tab) {
            CatalogScreen(place: .home, library: library).tabItem { Text("Home") }.tag(Tab.home)
            CatalogScreen(place: .films, library: library).tabItem { Text("Films") }.tag(Tab.films)
            CatalogScreen(place: .series, library: library).tabItem { Text("Series") }.tag(Tab.series)
            SearchScreen(library: library)
                .tabItem { Image(systemName: "magnifyingglass").accessibilityLabel("Search") }
                .tag(Tab.search)
            SettingsScreen(player: player, library: library).tabItem { Text("Settings") }.tag(Tab.settings)
        }
        // Pictures and white text need it, also if the Apple TV is set to light.
        .preferredColorScheme(.dark)
        #if DEBUG
            // `-probe <link>` at launch measures that, for the simulator check. The test server sends 40 Mbit/s.
            .task {
                guard let url = UserDefaults.standard.string(forKey: "probe").flatMap(URL.init(string:)) else { return }
                let stream = MediaStream(id: 0, name: "", details: nil, url: url, headers: [:], filename: nil)
                let speed = await SpeedProbe.measure(stream) ?? 0
                print("SPEED \(Int(speed / 1_000_000))")
                if (30_000_000...55_000_000).contains(speed) { print("READY speed") }
            }
        #endif
        // Going back is fine too. Then the defaults stay.
        .fullScreenCover(
            isPresented: .init {
                !picks.isSetUp
            } set: {
                if !$0 { picks.finishSetup() }
            }
        ) {
            NavigationStack { PickForm(player: player, isSetup: true) }.presentationBackground(.black)
        }
    }
}
