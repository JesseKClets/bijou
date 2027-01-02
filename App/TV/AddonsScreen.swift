import BijouCore
import SwiftUI

struct AddonsScreen: View {
    let library: AddonLibrary
    @State private var isPairing = UserDefaults.standard.bool(forKey: "pair")  // `-pair YES`, for screenshots
    @State private var removing: Addon?
    @State private var couldNotRemove = false

    var body: some View {
        List {
            Section {
                ForEach(library.list.addons) { addon in
                    Button {
                        removing = addon
                    } label: {
                        LabeledContent(addon.name, value: addon.address.hidden)
                    }
                    .accessibilityHint("Remove")
                }
                LabeledContent("Cinemeta", value: "Built in")
            }
            Section {
                Button("Add an Add-on") { isPairing = true }
            }
        }
        .plainBackground()
        .navigationTitle("Add-ons")
        .fullScreenCover(isPresented: $isPairing) {
            // Without this, the list shines through.
            PairingScreen(library: library).presentationBackground(.black)
        }
        .alert(
            removing.map { "Remove \($0.name)?" } ?? "",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            presenting: removing
        ) { addon in
            Button("Remove", role: .destructive) { couldNotRemove = !library.remove(addon.id) }
            Button("Cancel", role: .cancel) {}
        }
        .alert("The add-on could not be removed.", isPresented: $couldNotRemove) { Button("OK") {} }
    }
}
