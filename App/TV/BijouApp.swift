import SwiftUI

@main
struct BijouApp: App {
    @StateObject private var player = Player()
    @State private var library = AddonLibrary()

    var body: some Scene {
        WindowGroup {
            RootScreen(player: player, library: library)
        }
    }
}
