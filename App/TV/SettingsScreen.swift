import BijouPlayer
import SwiftUI

struct SettingsScreen: View {
    private enum Place: Hashable { case addons, picture }
    private enum Page: String, Identifiable {
        case soundTest, licenses
        var id: Self { self }
    }

    @ObservedObject var player: Player
    let library: AddonLibrary
    @State private var page: Page?
    @State private var path: [Place] =
        UserDefaults.standard.bool(forKey: "pair")
        ? [.addons] : UserDefaults.standard.bool(forKey: "choices") ? [.picture] : []

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                NavigationLink("Add-ons", value: Place.addons)
                NavigationLink("Picture and Sound", value: Place.picture)
                Button("Sound Test") { page = .soundTest }
                Button("Licenses") { page = .licenses }
                LabeledContent("Version", value: version)
            }
            .plainBackground()
            .navigationDestination(for: Place.self) { place in
                switch place {
                case .addons: AddonsScreen(library: library)
                case .picture: PickForm(player: player, isSetup: false)
                }
            }
        }
        .fullScreenCover(item: $page) { page in
            Group {
                switch page {
                case .soundTest: SoundTestApp(player: player).onDisappear { player.stop() }
                case .licenses: LicensesScreen()
                }
            }
            .presentationBackground(.black)
        }
    }
}
