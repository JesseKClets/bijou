import BijouCore
import SwiftUI

/// The streams of one film or episode, per add-on.
struct StreamScreen: View {
    private struct Load: Hashable {
        let addons: [AddonAddress]
        let attempt: Int
    }

    private struct Row: Hashable {
        let addon: AddonAddress
        /// Nothing for a message.
        var stream: MediaStream.ID?
    }

    let playable: Playable
    let library: AddonLibrary
    @State private var store = StreamStore()
    @State private var playing: Video?
    @State private var attempt = 0
    @State private var hasSelected = false
    @FocusState private var focused: Row?

    private var addons: [Addon] {
        #if DEBUG
            // `-addon http://localhost:8099/manifest.json` at launch replaces the user's add-ons, for the simulator check.
            if let link = UserDefaults.standard.string(forKey: "addon"), let address = try? AddonAddress(pasted: link) {
                return [Addon(address: address, name: "Test add-on")]
            }
        #endif
        return library.list.addons
    }

    var body: some View {
        content
            .toolbar(.hidden, for: .tabBar)
            .task(id: Load(addons: addons.map(\.address), attempt: attempt)) {
                await store.load(playable, from: addons)
                guard !Task.isCancelled else { return }
                #if DEBUG
                    // `-autoplay YES` at launch starts the first stream, for a look at the player.
                    if UserDefaults.standard.bool(forKey: "autoplay"), playing == nil,
                        case .list(let list) = store.sections?.first?.answer, let first = list.streams.first
                    {
                        play(first)
                    }
                #endif
            }
            .saysReady("streams", hasSelected)
            .fullScreenCover(item: $playing) { video in
                VideoScreen(video: video).presentationBackground(.black)
            }
    }

    @ViewBuilder private var content: some View {
        if let sections = store.sections {
            if sections.isEmpty {
                ContentUnavailableView {
                    Label("No streams", systemImage: "play.slash")
                } description: {
                    Text("None of your add-ons has streams for this. You can add one in Settings, under Add-ons.")
                } actions: {
                    Button("Try Again", action: retry)
                }
            } else {
                List {
                    Text(playable.name).font(.title2).bold().accessibilityAddTraits(.isHeader)
                    ForEach(sections) { section in
                        Section(section.name) { rows(section) }
                    }
                }
            }
        } else {
            ProgressView().focusable()
        }
    }

    @ViewBuilder private func rows(_ section: StreamStore.Section) -> some View {
        switch section.answer {
        case .waiting:
            ProgressView().frame(maxWidth: .infinity).focusable()
        case .failed:
            again("\(section.name) did not answer.", section)
        case .list(let list) where list.streams.isEmpty && list.torrents > 0:
            again(
                "\(section.name) only found torrents, and Bijou needs direct links. Set up a debrid service, such as TorBox, on the add-on's website, and add its new link.",
                section
            )
        case .list(let list) where list.streams.isEmpty:
            again("\(section.name) found nothing.", section)
        case .list(let list):
            ForEach(list.streams) { stream in
                Button {
                    play(stream)
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(stream.name).font(.headline)
                        if let details = stream.details {
                            Text(details).font(.caption).foregroundStyle(.secondary).lineLimit(4)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .focused($focused, equals: Row(addon: section.id, stream: stream.id))
                .onAppear { selectFirst(Row(addon: section.id, stream: stream.id)) }
            }
        }
    }

    private func again(_ message: String, _ section: StreamStore.Section) -> some View {
        Button(action: retry) {
            VStack(alignment: .leading, spacing: 6) {
                Text(message)
                Text("Try Again").font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .focused($focused, equals: Row(addon: section.id))
        .onAppear { selectFirst(Row(addon: section.id)) }
    }

    /// The first answer gets the focus. What arrives later does not take it away.
    private func selectFirst(_ row: Row) {
        guard !hasSelected else { return }
        hasSelected = true
        focused = row
    }

    private func retry() {
        store.clear()
        hasSelected = false
        attempt += 1
    }

    private func play(_ stream: MediaStream) {
        playing = Video(
            name: playable.name, url: stream.url, headers: stream.headers, playable: playable, version: stream.version,
            addons: addons.map(\.address))
    }
}
