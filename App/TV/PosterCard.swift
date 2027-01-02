import BijouCore
import SwiftUI

enum PosterSize {
    static let width: CGFloat = 280
    static let height: CGFloat = 420
    /// Room under a poster for the name.
    static let caption: CGFloat = 64
}

struct PosterPlaceholder: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 12).fill(.quaternary)
            .frame(width: PosterSize.width, height: PosterSize.height)
    }
}

/// A poster with the system focus effect. The name only shows under the focused one.
struct PosterCard: View {
    let title: Title

    var body: some View {
        NavigationLink(value: title) {
            Poster(title: title).hoverEffect(.highlight)
            Caption(text: title.name)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(title.name)
    }
}

/// Something the user has not finished. It goes straight to its streams.
private struct ContinueCard: View {
    let entry: WatchHistory.Entry
    let remove: () -> Void

    var body: some View {
        NavigationLink(value: entry.playable) {
            Poster(title: entry.playable.title)
                .overlay(alignment: .bottom) { WatchedBar(progress: entry.progress) }
                .hoverEffect(.highlight)
            Caption(text: entry.playable.episode ?? entry.playable.name)
        }
        .buttonStyle(.borderless)
        .contextMenu {
            OtherVersionsButton(playable: entry.playable)
            Button("Remove", systemImage: "trash", role: .destructive, action: remove)
        }
        .accessibilityLabel(entry.playable.name)
        .accessibilityValue("\(Int(entry.progress * 100)) percent watched")
    }
}

struct ContinueRow: View {
    let watched: WatchStore

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("Continue Watching").font(.headline).accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 48) {
                    ForEach(watched.history.unfinished, id: \.playable.title.id) { entry in
                        ContinueCard(entry: entry) { watched.remove(entry.playable.title.id) }
                    }
                }
            }
            .scrollClipDisabled()
        }
        .focusSection()
    }
}

/// How far the user got, at the bottom of a picture.
struct WatchedBar: View {
    let progress: Double

    var body: some View {
        ProgressView(value: progress).tint(.white).padding(16).accessibilityHidden(true)
    }
}

private struct Caption: View {
    @Environment(\.isFocused) private var isFocused
    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .lineLimit(1)
            .frame(width: PosterSize.width)
            .opacity(isFocused ? 1 : 0)
    }
}

private struct Poster: View {
    let title: Title

    var body: some View {
        WebImage(url: title.poster) {
            Rectangle().fill(.quaternary)
            // Until the poster is there, or if there is none.
            Text(title.name).font(.caption).multilineTextAlignment(.center).padding()
        }
        .frame(width: PosterSize.width, height: PosterSize.height)
        .clipShape(.rect(cornerRadius: 12))
    }
}
