import BijouCore
import SwiftUI

/// Where the user is in one tab.
@MainActor @Observable
final class Router {
    var path: NavigationPath
    init(_ path: NavigationPath = NavigationPath()) { self.path = path }

    /// Goes on with something else, so Back does not go through everything before it.
    func replaceLast(with playable: Playable) {
        var new = path
        if !new.isEmpty { new.removeLast() }
        new.append(playable)
        path = new
    }
}

/// Plays something from the beginning, also if the user stopped halfway.
struct FromStart: Hashable {
    let playable: Playable
}

/// The full list for something, instead of letting Bijou pick.
struct Versions: Hashable {
    let playable: Playable
}

/// Also works in the menu after holding a button, where a link does not.
struct OtherVersionsButton: View {
    let playable: Playable
    @Environment(Router.self) private var router

    var body: some View {
        Button("Other Versions") { router.path.append(Versions(playable: playable)) }
    }
}

extension View {
    func titleDestinations(_ library: AddonLibrary) -> some View {
        navigationDestination(for: Title.self) { TitleScreen(title: $0, library: library) }
            .navigationDestination(for: Playable.self) {
                StreamScreen(playable: $0, library: library, picks: true).id($0)
            }
            .navigationDestination(for: FromStart.self) {
                StreamScreen(playable: $0.playable, library: library, picks: true, start: 0).id($0)
            }
            .navigationDestination(for: Versions.self) {
                StreamScreen(playable: $0.playable, library: library, picks: false).id($0)
            }
    }
}
