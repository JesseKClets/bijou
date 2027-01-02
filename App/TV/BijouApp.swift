import BijouPlayer
import SwiftUI

@main
struct BijouApp: App {
    @StateObject private var player = Player()
    @State private var library = AddonLibrary()
    @State private var watched = WatchStore()
    @State private var tracks = TrackStore()
    @State private var picks = PickStore()

    var body: some Scene {
        WindowGroup {
            RootScreen(player: player, library: library).environment(watched).environment(tracks)
                .environment(picks)
        }
    }
}
