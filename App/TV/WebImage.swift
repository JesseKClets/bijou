import SwiftUI

/// A picture from the internet that fills its frame, with something else until it is there.
struct WebImage<Placeholder: View>: View {
    let url: URL?
    /// The most pixels it needs.
    var width: CGFloat?
    @ViewBuilder let placeholder: Placeholder
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image = image ?? url.flatMap({ PosterImages.cached($0, width: width) }) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                placeholder
            }
        }
        .task(id: url) {
            guard let url else { return }
            let loaded = await PosterImages.load(url, width: width)
            guard !Task.isCancelled else { return }
            image = loaded
        }
    }
}
