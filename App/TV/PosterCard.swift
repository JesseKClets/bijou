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
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image = image ?? title.poster.flatMap(PosterImages.cached) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Rectangle().fill(.quaternary)
                // Until the poster is there, or if there is none.
                Text(title.name).font(.caption).multilineTextAlignment(.center).padding()
            }
        }
        .frame(width: PosterSize.width, height: PosterSize.height)
        .clipShape(.rect(cornerRadius: 12))
        .task(id: title.poster) {
            guard let url = title.poster else { return }
            image = await PosterImages.load(url)
        }
    }
}
