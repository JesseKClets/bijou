import BijouCore
import SwiftUI

/// Picks the best stream of one film or episode and plays it, or shows all of them per add-on.
struct StreamScreen: View {
    private struct Load: Hashable {
        let addons: [AddonAddress]
        let attempt: Int
    }

    private struct Row: Hashable {
        /// Nothing for the one Bijou picked.
        let addon: AddonAddress?
        /// Nothing for a message.
        var stream: MediaStream.ID?
    }

    let playable: Playable
    let library: AddonLibrary
    /// Whether Bijou picks one. If nothing plays, the list still comes.
    let picks: Bool
    /// In seconds. Nothing means where the user stopped last time.
    var start: Double?
    /// How long slow add-ons get, if there is something to play already.
    private static let patience = Duration.seconds(5)

    @State private var store = StreamStore()
    @State private var isPlaying = false
    /// Nothing between two tries.
    @State private var playing: Playing?
    @State private var tries = Tries()
    /// The best one that plays, but in another language. For when there is nothing else, as with a Korean film.
    @State private var spare: (stream: MediaStream, language: Language)?
    @State private var accepts: Set<Language> = []
    @State private var trying: Task<Void, Never>?
    @State private var loading: Task<Void, Never>?
    /// Slow add-ons get their time once, not before every try.
    @State private var started = ContinuousClock.now
    /// The last complete answers, because the list can be loading again while a video is on top.
    @State private var found: [[MediaStream]] = []
    @State private var showsList = false
    @State private var hasMeasured = false
    /// Why the list is there although the user did not ask for it.
    @State private var reason: String?
    @Environment(PickStore.self) private var memory
    @Environment(\.dismiss) private var dismiss
    @State private var attempt = 0
    @State private var hasSelected = false
    /// After that, it goes on where the user stopped, also after From the Start.
    @State private var hasPlayed = false
    /// The next episode, once it is known.
    @State private var next: Playable?
    @State private var goesOn = false
    @Environment(Router.self) private var router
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
        Group {
            if picks, !showsList {
                StartView(name: playable.name, picture: playable.picture, status: "finding the best version")
                    .focusable()
            } else {
                content
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .task(id: Load(addons: addons.map(\.address), attempt: attempt)) {
            if picks, !showsList {
                // Not stopped by the player on top, because a slow add-on can have the next version.
                if loading == nil { loading = Task { await store.load(playable, from: addons) } }
                return
            }
            await store.load(playable, from: addons)
            guard !Task.isCancelled else { return }
            #if DEBUG
                // `-autoplay YES` at launch starts the first stream, for a look at the player.
                if !picks, UserDefaults.standard.bool(forKey: "autoplay"), playing == nil,
                    case .list(let list) = store.sections?.first?.answer, let first = list.streams.first
                {
                    // `-broken YES` takes the last one, which does not exist on the test server.
                    play(UserDefaults.standard.bool(forKey: "broken") ? list.streams.last ?? first : first)
                }
            #endif
        }
        .saysReady("streams", hasSelected)
        .task {
            // Coming back from the player is not a reason to start again.
            if picks, !showsList, playing == nil, trying == nil { tryNext() }
        }
        .fullScreenCover(isPresented: $isPlaying, onDismiss: closed) {
            PlayingScreen(
                playing: $playing, playable: playable, ended: ended, smaller: smaller(than:), playSmaller: playSmaller,
                next: next
            ) {
                goesOn = true
                isPlaying = false
            }
            .presentationBackground(.black)
        }
        .onDisappear {
            if !isPlaying {
                trying?.cancel()
                loading?.cancel()
            }
        }
    }

    /// The list on the right, with the picture of the film still there.
    private var content: some View {
        HStack(spacing: 0) {
            Text(playable.name).font(.title2).bold().lineLimit(3).accessibilityAddTraits(.isHeader)
                .padding(80)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            panel
                .padding(.horizontal, 60)
                .frame(width: 900)
                .frame(maxHeight: .infinity)
                .background(.regularMaterial)
        }
        .background {
            ZStack {
                Color.black
                WebImage(url: playable.picture) { Color.clear }
                LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
            }
            .accessibilityHidden(true)
        }
        .ignoresSafeArea()
    }

    @ViewBuilder private var panel: some View {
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
                list(sections)
            }
        } else {
            ProgressView().focusable()
        }
    }

    private func list(_ sections: [StreamStore.Section]) -> some View {
        // Only when everyone answered, so it does not change all the time. And not one that did not play.
        let best =
            store.isDone
            ? memory.picker(for: playable).ranked(store.lists).first { !tries.hasTried($0.stream) } : nil
        let first = best.map { Row(addon: nil, stream: $0.stream.id) } ?? firstRow(sections)
        return ScrollViewReader { scroll in
            List {
                if let reason { Text(reason).font(.callout).foregroundStyle(.secondary) }
                if let best {
                    Section("Bijou's Pick") {
                        Button {
                            play(best.stream, note: best.note)
                        } label: {
                            VersionRow(stream: best.stream, playable: playable, why: best.why)
                        }
                        .focused($focused, equals: Row(addon: nil, stream: best.stream.id))
                        .id(Row(addon: nil, stream: best.stream.id))
                    }
                }
                ForEach(sections) { section in
                    if !isOnly(best, in: section) {
                        Section(section.name) { rows(section, without: best?.stream.url) }
                    }
                }
            }
            .contentMargins(.vertical, 60, for: .scrollContent)
            .onChange(of: first, initial: true) { _, first in
                // The first answer gets the focus. What arrives later does not take it away.
                guard let first, !hasSelected else { return }
                hasSelected = true
                Task {
                    // The row has to be there first.
                    try? await Task.sleep(for: .milliseconds(50))
                    scroll.scrollTo(first, anchor: .top)
                    focused = first
                }
            }
        }
    }

    /// Nothing until an add-on answers.
    private func firstRow(_ sections: [StreamStore.Section]) -> Row? {
        for section in sections {
            switch section.answer {
            case .waiting: continue
            case .failed: return Row(addon: section.id)
            case .list(let list): return Row(addon: section.id, stream: list.streams.first?.id)
            }
        }
        return nil
    }

    /// Nothing else is left for that add-on.
    private func isOnly(_ best: Pick?, in section: StreamStore.Section) -> Bool {
        guard let best, case .list(let list) = section.answer, !list.streams.isEmpty else { return false }
        return list.streams.allSatisfy { $0.url == best.stream.url }
    }

    @ViewBuilder private func rows(_ section: StreamStore.Section, without best: URL?) -> some View {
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
            ForEach(list.streams.filter { $0.url != best }) { stream in
                Button {
                    play(stream)
                } label: {
                    VersionRow(stream: stream, playable: playable)
                }
                .focused($focused, equals: Row(addon: section.id, stream: stream.id))
                .id(Row(addon: section.id, stream: stream.id))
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
        .id(Row(addon: section.id))
    }

    private func retry() {
        store.clear()
        hasSelected = false
        attempt += 1
    }

    private func play(_ stream: MediaStream, note: String? = nil, isPick: Bool = false, from start: Double? = nil) {
        // The player on top can stop a list that is still loading.
        if store.sections != nil { found = store.lists }
        let video = Video(
            name: playable.name, url: stream.url, headers: stream.headers, playable: playable, version: stream.version,
            about: [stream.name, stream.details, stream.filename].compactMap { $0 },
            size: Release(stream, title: playable.title.name).size, addons: addons.map(\.address),
            catalogs: library.addresses, note: note, isPick: isPick,
            accepts: accepts.union([memory.language(for: playable)].compactMap { $0 }),
            start: start ?? (hasPlayed ? nil : self.start))
        playing = Playing(video: video, stream: stream)
        isPlaying = true
    }

    // MARK: Picking

    /// Plays the best one that was not tried yet. Waits a moment for slow add-ons.
    private func tryNext() {
        trying?.cancel()
        let isNext = isPlaying
        trying = Task {
            // Pressing Back between two versions ends it.
            while !Task.isCancelled, isPlaying || !isNext {
                if store.sections != nil { found = store.lists }
                let isDone = store.isDone || (store.sections == nil && !found.isEmpty)
                if isDone || ContinuousClock.now - started > Self.patience {
                    await measureOnce()
                    guard !Task.isCancelled, isPlaying || !isNext else { return }
                    var picker = memory.picker(for: playable)
                    // More from the same makers would speak that language too.
                    if spare != nil { picker.before = .init() }
                    if let pick = tries.next(picker.ranked(found)) {
                        return play(pick.stream, note: pick.note, isPick: true)
                    }
                    if isDone || tries.isOver { return playSpare() }
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    /// The first time, before there is a speed from playing. At most 3 seconds.
    private func measureOnce() async {
        let picks = memory.picker(for: playable).ranked(found)
        guard memory.speed == nil, !hasMeasured, picks.count > 1 else { return }
        hasMeasured = true
        let speed = await SpeedProbe.measure(picks[0].stream)
        if !Task.isCancelled { memory.learn(speed: speed) }
    }

    private func smaller(than stream: MediaStream) -> Pick? {
        // Not one that did not play.
        let lists = (store.sections == nil ? found : store.lists).map { $0.filter { !tries.hasTried($0) } }
        return memory.picker(for: playable).smaller(than: stream, in: lists)
    }

    /// Only after the user asked for it.
    private func playSmaller(_ pick: Pick, from spot: Double) {
        trying?.cancel()
        playing = nil
        trying = Task {
            // The old player needs a moment to let go of the sound.
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, isPlaying else { return }
            play(pick.stream, note: pick.note, from: spot)
        }
    }

    private func playSpare() {
        guard let (stream, language) = spare, !accepts.contains(language) else { return showList() }
        accepts.insert(language)
        play(stream, note: "Only found in \(language.name)", isPick: true)
    }

    private func showList() {
        if found.contains(where: { !$0.isEmpty }) {
            reason = tries.hasTried ? "These did not play. Choose another one." : "Nothing fits. Choose one yourself."
        }
        showsList = true
        isPlaying = false
    }

    private func ended(_ video: Video, _ stream: MediaStream, _ plays: Bool, _ other: Language?) {
        // A late answer of one that is gone already.
        guard isPlaying, playing?.video.id == video.id else { return }
        if plays {
            hasPlayed = true
            if next == nil, playable.kind == .series { Task { next = await findNext() } }
            memory.remember(stream, for: playable, in: other)
        } else if video.isPick {
            if let other, spare == nil { spare = (stream, other) }
            playing = nil
            tryNext()
        }
    }

    private func findNext() async -> Playable? {
        guard let series = try? await Fetch.details(.series, playable.title.id, from: library.addresses),
            let episode = series.episode(after: playable.id, now: .now)
        else { return nil }
        var next = Playable(episode, of: playable.title, length: series.length)
        next.picture = episode.thumbnail ?? series.background
        return next
    }

    private func closed() {
        trying?.cancel()
        playing = nil
        if goesOn, let next { return router.replaceLast(with: next) }
        // Back from a picked film goes to where Play was.
        if picks, !showsList { dismiss() }
    }
}

/// "4K · Dolby 5.1 · 14 GB", and one line about it. Never the raw file name.
private struct VersionRow: View {
    let stream: MediaStream
    let playable: Playable
    var why: String?
    @Environment(PickStore.self) private var memory

    var body: some View {
        let release = Release(stream, title: playable.title.name, episode: playable.episodeName)
        VStack(alignment: .leading, spacing: 6) {
            Text(release.label).font(.headline)
            if let line = why ?? release.about(for: memory.settings.language) {
                Text(line).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct Playing {
    let video: Video
    let stream: MediaStream
}

/// The player, or nothing yet between two tries.
/// A view of its own with a binding: a cover that reads the state directly can open with the old one.
private struct PlayingScreen: View {
    @Binding var playing: Playing?
    let playable: Playable
    let ended: (Video, MediaStream, Bool, Language?) -> Void
    let smaller: (MediaStream) -> Pick?
    let playSmaller: (Pick, Double) -> Void
    let next: Playable?
    let playNext: () -> Void

    var body: some View {
        if let playing {
            VideoScreen(
                video: playing.video, onResult: { ended(playing.video, playing.stream, $0, $1) },
                smaller: { smaller(playing.stream) }, onSmaller: playSmaller, next: next, onNext: playNext
            )
            .id(playing.video.id)
        } else {
            StartView(name: playable.name, picture: playable.picture).focusable()
        }
    }
}
