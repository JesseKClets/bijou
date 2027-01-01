import SwiftUI

@main
struct BijouApp: App {
    @StateObject private var player = Player()
    @State private var library = AddonLibrary()
    @State private var watched = WatchStore()

    var body: some Scene {
        WindowGroup {
            RootScreen(player: player, library: library).environment(watched)
        }
    }
}
