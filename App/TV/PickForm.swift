import BijouCore
import BijouPlayer
import SwiftUI

/// What Bijou should pick. Once at the start, and later under Settings.
struct PickForm: View {
    @ObservedObject var player: Player
    let isSetup: Bool
    @Environment(PickStore.self) private var picks
    @Environment(\.dismiss) private var dismiss
    @State private var testsSound = false

    private var isReceiver: Binding<Bool> {
        Binding {
            picks.settings.speakers.isReceiver
        } set: { isReceiver in
            guard isReceiver != picks.settings.speakers.isReceiver else { return }
            picks.settings.speakers = isReceiver ? .surround : .tv
        }
    }

    var body: some View {
        @Bindable var picks = picks
        List {
            Section {
                question("Highest quality", $picks.settings.quality) {
                    Text("4K").tag(PickSettings.Quality.p2160)
                    Text("1080p").tag(PickSettings.Quality.p1080)
                }
                question("Where does your sound come from?", isReceiver) {
                    Text("TV").tag(false)
                    Text("Soundbar or receiver").tag(true)
                }
                if picks.settings.speakers.isReceiver {
                    question("How many speakers?", $picks.settings.speakers) {
                        Text("Two").tag(PickSettings.Speakers.two)
                        Text("5.1").tag(PickSettings.Speakers.surround)
                        Text("7.1 / Atmos").tag(PickSettings.Speakers.atmos)
                    }
                    Button("Test Speakers") { testsSound = true }
                }
                question("Language", $picks.settings.language) {
                    ForEach(Language.common, id: \.self) { Text($0.name).tag($0) }
                }
                if !isSetup {
                    question("File size", $picks.settings.fileSize) {
                        Text("Automatic").tag(PickSettings.FileSize.automatic)
                        Text("Smaller").tag(PickSettings.FileSize.smaller)
                        Text("Best quality").tag(PickSettings.FileSize.best)
                    }
                }
            } footer: {
                Text("Bijou uses this to pick the best version. It does not change your Apple TV's settings.")
            }
            if isSetup { Button("Done") { dismiss() } }
        }
        .pickerStyle(.menu)
        .plainBackground()
        .navigationTitle("Picture and Sound")
        .fullScreenCover(isPresented: $testsSound) {
            SoundTestApp(player: player).onDisappear { player.stop() }.presentationBackground(.black)
        }
        .saysReady(isSetup ? "setup" : "choices", true)
    }

    /// A menu alone only shows the answer.
    private func question<Value: Hashable>(
        _ text: String, _ answer: Binding<Value>, @ViewBuilder answers: () -> some View
    ) -> some View {
        LabeledContent(text) {
            Picker(text, selection: answer, content: answers).labelsHidden()
        }
    }
}
