import SwiftUI

extension View {
    /// The same plain background on every screen without a picture.
    func plainBackground() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity).background { Color.black.ignoresSafeArea() }
    }
}

/// Makes a picture dark where the text is: on the left and at the bottom.
struct TextShade: View {
    var body: some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.85), location: 0), .init(color: .black.opacity(0.65), location: 0.4),
                    .init(color: .clear, location: 0.8),
                ],
                startPoint: .leading, endPoint: .trailing)
            LinearGradient(
                stops: [.init(color: .clear, location: 0.3), .init(color: .black.opacity(0.9), location: 0.85)],
                startPoint: .top, endPoint: .bottom)
        }
    }
}
