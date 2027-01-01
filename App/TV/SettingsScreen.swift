import SwiftUI

struct SettingsScreen: View {
    private enum Page: String, Identifiable {
        case soundTest, licenses
        var id: Self { self }
    }

    @ObservedObject var player: Player
    @State private var page: Page?

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }

    var body: some View {
        NavigationStack {
            List {
                Button("Sound Test") { page = .soundTest }
                Button("Licenses") { page = .licenses }
                LabeledContent("Version", value: version)
            }
            .navigationTitle("Settings")
        }
        .fullScreenCover(item: $page) { page in
            switch page {
            case .soundTest: SoundTestApp(player: player).onDisappear { player.stop() }
            case .licenses: LicensesScreen()
            }
        }
    }
}
