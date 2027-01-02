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
                Heading(name: title.name, facts: [], description: nil)
                ProgressView()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: title.kind == .film ? TitleLayout.film : TitleLayout.series, alignment: .top)
                    .focusable()
            }
        case .ready(let details):
            VStack(alignment: .leading, spacing: 24) {
                Heading(name: details.name, facts: details.facts, description: details.description)
                if details.kind == .film {
                    PlayButtons(playable: Playable(film: details.title(from: title), length: details.length))
                        .frame(height: TitleLayout.film, alignment: .top)
                } else {
                    EpisodePicker(series: details, title: details.title(from: title))
                        .frame(height: TitleLayout.series, alignment: .top)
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

    private var background: some View {
        ZStack {
            Color.black
            if case .ready(let details) = phase {
                WebImage(url: details.background) { Color.clear }
            }
            // Dark where the text is.
            LinearGradient(
                stops: [.init(color: .clear, location: 0.1), .init(color: .black.opacity(0.85), location: 0.7)],
                startPoint: .top, endPoint: .bottom)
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
    static let series: CGFloat = 430
}

private struct Heading: View {
    let name: String
    let facts: [String]
    let description: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(name).font(.title).bold().lineLimit(2).accessibilityAddTraits(.isHeader)
            Text(facts.isEmpty ? " " : facts.joined(separator: "  ·  ")).font(.caption).foregroundStyle(
                .white.opacity(0.85))
            Text(description ?? " ")
                .font(.callout)
                .lineLimit(3, reservesSpace: true)
                .frame(maxWidth: 1100, alignment: .leading)
        }
    }
}

private struct PlayButtons: View {
    let playable: Playable
    @Environment(WatchStore.self) private var watched
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 32) {
            NavigationLink(value: playable) {
                Label(watched.history.position(of: playable) == nil ? "Play" : "Resume", systemImage: "play.fill")
            }
            .contextMenu { OtherVersionsButton(playable: playable) }
            .focused($isFocused)
            OtherVersionsButton(playable: playable).controlSize(.small)
        }
        .focusSection()
        .onAppear { isFocused = true }
    }
}

private struct EpisodePicker: View {
    let series: TitleDetails
    let title: Title
    @State private var chosen: Int?

    /// The first season, until the user picks one.
    private var season: Season? { series.seasons.first { $0.number == chosen } ?? series.seasons.first }

    var body: some View {
        if let season {
            VStack(alignment: .leading, spacing: 40) {
                if series.seasons.count > 1 {
                    Menu(season.name) {
                        ForEach(series.seasons) { other in
                            Button(other.name) { chosen = other.number }
                        }
                    }
                } else {
                    Text(season.name).font(.headline)
                }
                EpisodeRow(title: title, length: series.length, season: season).id(season.number)
            }
        } else {
            Text("There are no episodes yet.").foregroundStyle(.secondary).focusable()
        }
    }
}

private struct EpisodeRow: View {
    let title: Title
    let length: Double?
    let season: Season
    @FocusState private var focused: Episode.ID?

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 40) {
                ForEach(season.episodes) { episode in
                    EpisodeCard(playable: Playable(episode, of: title, length: length), episode: episode)
                        .focused($focused, equals: episode.id)
                }
            }
        }
        .scrollClipDisabled()
        .focusSection()
        // The episodes are what people come for, so start there and not at the season.
        .defaultFocus($focused, season.episodes.first?.id)
        .onAppear { focused = season.episodes.first?.id }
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
    }
}
