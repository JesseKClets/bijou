import SwiftUI

@main
struct BijouApp: App {
    @StateObject private var player = Player()

    var body: some Scene {
        WindowGroup {
            SoundTestApp(player: player)
        }
    }
}
