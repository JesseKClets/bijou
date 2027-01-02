import BijouCore
import SwiftUI

/// A film, or a series with its seasons and episodes.
struct TitleScreen: View {
    private enum Phase {
        case loading
        case ready(TitleDetails)
        case failed
    }

    let title: Title
    let library: AddonLibrary
    @State private var phase = Phase.loading
    @State private var attempt = 0

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .background { background }
            .toolbar(.hidden, for: .tabBar)
            .task(id: attempt) { await load() }
            .saysReady("title", isReady)
    }

    private var isReady: Bool {
        if case .ready = phase { true } else { false }
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .loading:
            // The name is known already. The rest gets its final size, so nothing jumps.
            VStack(alignment: .leading, spacing: 24) {
                Heading(
                    name: title.name, facts: [], description: nil, isSeries: title.kind == .series,
                    lines: title.kind == .series ? 2 : 3)
                ProgressView()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: title.kind == .film ? TitleLayout.film : TitleLayout.series, alignment: .top)
                    .focusable()
            }
        case .ready(let details):
            VStack(alignment: .leading, spacing: 24) {
                if details.kind == .film {
                    Heading(name: details.name, facts: details.facts, description: details.description)
                    PlayButtons(playable: film(details)).frame(height: TitleLayout.film, alignment: .top)
                } else {
                    SeriesView(series: details, title: details.title(from: title))
                }
            }
        case .failed:
            ContentUnavailableView {
                Label("Can't load \(title.name)", systemImage: "wifi.exclamationmark")
            } actions: {
                Button("Try Again") { attempt += 1 }
            }
        }
    }

    private func film(_ details: TitleDetails) -> Playable {
        var film = Playable(film: details.title(from: title), length: details.length)
        film.picture = details.background
        return film
    }

    private var background: some View {
        ZStack {
            Color.black
            if case .ready(let details) = phase {
                WebImage(url: details.background) { Color.clear }
            }
            TextShade()
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private func load() async {
        // Coming back from an episode is not a reason to load again.
        if case .ready = phase { return }
        phase = .loading
        let details = try? await Fetch.details(title.kind, title.id, from: library.addresses)
        guard !Task.isCancelled else { return }
        phase = details.map { .ready($0) } ?? .failed
    }
}

private enum TitleLayout {
    static let film: CGFloat = 100
    /// The button, the seasons and the episodes.
    static let series: CGFloat = 560
}

struct Heading: View {
    let name: String
    let facts: [String]
    let description: String?
    /// One line for the name, so nothing jumps.
    var isSeries = false
    var lines = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(name).font(.title).bold()
                .lineLimit(isSeries ? 1 : 2).minimumScaleFactor(isSeries ? 0.6 : 1)
                .frame(height: isSeries ? 90 : nil, alignment: .bottomLeading)
                .accessibilityAddTraits(.isHeader)
            Text(facts.isEmpty ? " " : facts.joined(separator: "  ·  ")).font(.caption).lineLimit(1)
                .foregroundStyle(.white.opacity(0.85))
            Text(description ?? " ")
                .font(.callout)
                .lineLimit(lines, reservesSpace: true)
                .frame(maxWidth: 1100, alignment: .leading)
        }
    }
}

extension WatchHistory.Entry {
    /// "1 h 3 min left"
    var left: String {
        let time = Duration.seconds(max(duration - position, 60))
        return "\(time.formatted(.units(allowed: [.hours, .minutes], width: .narrow))) left"
    }
}

private struct PlayButtons: View {
    let playable: Playable
    @Environment(WatchStore.self) private var watched
    @FocusState private var isFocused: Bool

    var body: some View {
        let entry = watched.history.entries.first { $0.id == playable.id }
        HStack(spacing: 32) {
            NavigationLink(value: playable) {
                Label(entry.map { "Resume, \($0.left)" } ?? "Play", systemImage: "play.fill")
            }
            .contextMenu { OtherVersionsButton(playable: playable) }
            .focused($isFocused)
            if entry != nil { NavigationLink("From the Start", value: FromStart(playable: playable)) }
            OtherVersionsButton(playable: playable)
        }
        .focusSection()
        .onAppear { isFocused = true }
    }
}

/// The seasons, the episodes of one of them, and the text about what is selected.
private struct SeriesView: View {
    private enum Focus: Hashable {
        case play
        case season(Int)
        case episode(Episode.ID)
    }

    let series: TitleDetails
    let title: Title
    @Environment(WatchStore.self) private var watched
    /// Nothing until the user picks a season.
    @State private var chosen: Int?
    /// Where the text stays when the focus is gone for a moment.
    @State private var selected: Episode?
    /// The season that was scrolled to its episode already. Coming back is not a reason to do that again.
    @State private var placed: Int?
    @FocusState private var focus: Focus?

    private var current: Episode? { watched.history.current(in: series, now: .now) }
    private var season: Season? {
        let number = chosen ?? current?.season
        return series.seasons.first { $0.number == number } ?? series.seasons.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            heading
            Group {
                if let season {
                    VStack(alignment: .leading, spacing: 30) {
                        if let current { play(current) }
                        seasons(season)
                        episodes(season)
                    }
                } else {
                    Text("There are no episodes yet.").foregroundStyle(.secondary).focusable()
                }
            }
            .frame(height: TitleLayout.series, alignment: .top)
        }
        .onChange(of: focus) { _, focus in
            switch focus {
            case .episode(let id): selected = season?.episodes.first { $0.id == id }
            case .play: selected = current
            case .season: selected = nil
            case nil: break
            }
        }
    }

    @ViewBuilder private var heading: some View {
        // At first the focus is not there yet.
        if let selected = selected ?? (placed == nil ? current : nil) {
            Heading(
                name: series.name, facts: facts(selected), description: selected.description, isSeries: true, lines: 2)
        } else {
            Heading(
                name: series.name, facts: series.facts, description: series.description, isSeries: true, lines: 2)
        }
    }

    /// Goes on with the series. The text above says which episode that is.
    private func play(_ episode: Episode) -> some View {
        let playable = playable(episode)
        let entry = watched.history.entries.first { $0.id == episode.id }
        return NavigationLink(value: playable) {
            Label(entry.map { "Resume, \($0.left)" } ?? "Play", systemImage: "play.fill")
        }
        .contextMenu { OtherVersionsButton(playable: playable) }
        .focused($focus, equals: .play)
        .accessibilityHint(playable.name)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 80)
        .focusSection()
    }

    private func facts(_ episode: Episode) -> [String] {
        let playable = playable(episode)
        let time: String? =
            if let entry = watched.history.entries.first(where: { $0.id == episode.id }) {
                entry.left
            } else {
                playable.length.map {
                    Duration.seconds($0).formatted(.units(allowed: [.hours, .minutes], width: .narrow))
                }
            }
        return [playable.episode, episode.name, time].compactMap { $0 }
    }

    private func playable(_ episode: Episode) -> Playable {
        var playable = Playable(episode, of: title, length: series.length)
        playable.picture = episode.thumbnail ?? series.background
        return playable
    }

    @ViewBuilder private func seasons(_ season: Season) -> some View {
        if series.seasons.count > 1 {
            ScrollViewReader { scroll in
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 24) {
                        ForEach(series.seasons) { other in
                            Button(other.name) { chosen = other.number }
                                .focused($focus, equals: .season(other.number))
                                .opacity(other.number == season.number ? 1 : 0.6)
                                .accessibilityAddTraits(other.number == season.number ? .isSelected : [])
                                .id(other.number)
                        }
                    }
                }
                .scrollClipDisabled()
                .frame(height: 70)
                .focusSection()
                // Going up from the episodes lands on their own season.
                .defaultFocus($focus, .season(season.number))
                .onAppear { scroll.scrollTo(season.number, anchor: .center) }
            }
        } else {
            Text(season.name).font(.headline).frame(height: 70)
        }
    }

    private func episodes(_ season: Season) -> some View {
        let start = season.number == current?.season ? current : season.episodes.first
        return ScrollViewReader { scroll in
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 40) {
                    ForEach(season.episodes) { episode in
                        EpisodeCard(playable: playable(episode), episode: episode)
                            .focused($focus, equals: .episode(episode.id))
                            .id(episode.id)
                    }
                }
            }
            .scrollClipDisabled()
            .focusSection()
            .defaultFocus($focus, start.map { .episode($0.id) })
            .task {
                guard let start, placed != season.number else { return }
                scroll.scrollTo(start.id, anchor: .center)
                // Far away, the card has to be made first.
                try? await Task.sleep(for: .milliseconds(50))
                guard !Task.isCancelled else { return }
                placed = season.number
                // Picking another season keeps the focus on its button.
                if chosen == nil { focus = current == nil ? .episode(start.id) : .play }
            }
        }
        .id(season.number)
    }
}

private struct EpisodeCard: View {
    private static let width: CGFloat = 400

    let playable: Playable
    let episode: Episode
    @Environment(WatchStore.self) private var watched

    private var progress: Double? {
        watched.history.entries.first { $0.id == episode.id }?.progress
    }

    private var isFinished: Bool { watched.history.isFinished(episode.id) }

    private var upcoming: String? {
        guard let released = episode.released, !episode.isOut(now: .now) else { return nil }
        return released.formatted(date: .abbreviated, time: .omitted)
    }

    var body: some View {
        NavigationLink(value: playable) {
            WebImage(url: episode.thumbnail) {
                Rectangle().fill(.quaternary)
                Image(systemName: "tv").font(.largeTitle).foregroundStyle(.secondary)
            }
            .frame(width: Self.width, height: Self.width * 9 / 16)
            .overlay(alignment: .bottom) { if let progress { WatchedBar(progress: progress) } }
            .overlay(alignment: .topTrailing) {
                if isFinished {
                    Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette)
                        .foregroundStyle(.black, .white).padding(16)
                }
            }
            .clipShape(.rect(cornerRadius: 12))
            .hoverEffect(.highlight)
            Text("\(episode.number). \(episode.name)")
                .font(.caption).lineLimit(1)
                .frame(width: Self.width, alignment: .leading)
            if let upcoming {
                Text(upcoming).font(.caption2).foregroundStyle(.secondary)
                    .frame(width: Self.width, alignment: .leading)
            }
        }
        .buttonStyle(.borderless)
        .contextMenu { OtherVersionsButton(playable: playable) }
        .accessibilityLabel("Episode \(episode.number), \(episode.name)")
        .accessibilityValue(isFinished ? "Watched" : progress.map { "\(Int($0 * 100)) percent watched" } ?? "")
    }
}
