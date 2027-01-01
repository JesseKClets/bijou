import BijouCore
import CoreImage.CIFilterBuiltins
import SwiftUI

/// Adding an add-on: scan, paste on the phone, confirm on the TV.
struct PairingScreen: View {
    private enum Step {
        case starting
        case code(URL)
        case checking(AddonAddress)
        case confirm(Addon, Manifest)
        case problem(String)
    }

    let library: AddonLibrary
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var server = PairingServer()
    @State private var step = Step.starting
    @State private var attempt = 0
    @State private var wasInBackground = false

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task(id: attempt) { await showCodes() }
            .onDisappear { server.stop() }
            .onChange(of: scenePhase) { _, phase in
                // tvOS closes the server while the app is in the background. Control Center does not count.
                if phase == .background { wasInBackground = true }
                guard phase == .active, wasInBackground else { return }
                wasInBackground = false
                if case .code = step { attempt += 1 }
            }
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .starting:
            ProgressView().focusable()
        case .code(let url):
            CodeView(url: url)
        case .checking(let address):
            ProgressView("Checking \(address.hidden)")
                .focusable()
                .task { await check(address) }
        case .confirm(let addon, let manifest):
            ConfirmView(addon: addon, manifest: manifest) {
                if library.add(addon) {
                    dismiss()
                } else {
                    step = .problem("The Apple TV could not save this add-on.")
                }
            } cancel: {
                dismiss()
            }
        case .problem(let text):
            ContentUnavailableView {
                Label("That did not work", systemImage: "exclamationmark.triangle")
            } description: {
                Text(text)
            } actions: {
                Button("Try Again") { attempt += 1 }
            }
        }
    }

    /// Shows a code, and a new one each time it expires.
    private func showCodes() async {
        step = .starting
        while !Task.isCancelled {
            let url = await server.start(onLink: { step = .checking($0) })
            // Left, or started again, while the server was starting. Whoever replaced this has its own code.
            guard !Task.isCancelled else { return }
            guard let url else {
                step = .problem("Connect your Apple TV to your home network first.")
                return
            }
            #if DEBUG
                print("PAIRING \(url)")  // for the simulator check, never in a release
            #endif
            step = .code(url)
            try? await Task.sleep(for: .seconds(Pairing.lifetime))
            guard case .code = step else { return }
        }
    }

    private func check(_ address: AddonAddress) async {
        do {
            let manifest = try await Fetch.manifest(address)
            if manifest.needsSetup {
                step = .problem("Set up this add-on on its website first, then copy the link you get there.")
            } else {
                step = .confirm(Addon(address: address, name: manifest.name), manifest)
            }
        } catch is DecodingError {
            step = .problem("There is no add-on at \(address.hidden).")
        } catch {
            guard !Task.isCancelled else { return }
            step = .problem("No answer from \(address.hidden). Check the link.")
        }
    }
}

private struct CodeView: View {
    let url: URL

    var body: some View {
        HStack(spacing: 100) {
            if let code = Self.qrCode(url.absoluteString) {
                Image(decorative: code, scale: 1)
                    .interpolation(.none).resizable().scaledToFit()
                    .padding(32)
                    .frame(width: 520, height: 520)
                    .background(.white, in: .rect(cornerRadius: 24))
            }
            VStack(alignment: .leading, spacing: 32) {
                Text("Add an Add-on").font(.title2).bold()
                Label("Scan the code with your phone", systemImage: "1.circle")
                Label("Paste the add-on link", systemImage: "2.circle")
                Label("Confirm here", systemImage: "3.circle")
                Text("Your phone must be on the same network.\n\(url.absoluteString)")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        // Something must have focus, or the Back button on the remote closes the whole app.
        .focusable()
    }

    private static func qrCode(_ text: String) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        guard let image = filter.outputImage else { return nil }
        return CIContext().createCGImage(image, from: image.extent)
    }
}

private struct ConfirmView: View {
    let addon: Addon
    let manifest: Manifest
    let add: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(spacing: 32) {
            AsyncImage(url: manifest.logo) { image in
                image.resizable().scaledToFit()
            } placeholder: {
                Image(systemName: "puzzlepiece.extension").font(.system(size: 90)).foregroundStyle(.secondary)
            }
            .frame(width: 200, height: 200)
            .clipShape(.rect(cornerRadius: 24))
            .accessibilityHidden(true)
            Text(manifest.name).font(.title2).bold()
            Text([manifest.summary, addon.address.hidden].filter { !$0.isEmpty }.joined(separator: "\n"))
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            HStack(spacing: 40) {
                Button("Add", action: add)
                Button("Cancel", role: .cancel, action: cancel)
            }
        }
    }
}
