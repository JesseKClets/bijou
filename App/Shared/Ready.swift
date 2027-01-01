import SwiftUI

extension View {
    /// Tells the simulator check that this screen is visible and loaded. Does nothing in a release.
    @ViewBuilder func saysReady(_ screen: String, _ isReady: Bool) -> some View {
        #if DEBUG
            task(id: isReady) {
                guard isReady else { return }
                // In the simulator, the app can run while the home screen is still on top.
                while !Task.isCancelled, UIApplication.shared.applicationState != .active {
                    try? await Task.sleep(for: .milliseconds(100))
                }
                if !Task.isCancelled { print("READY \(screen)") }
            }
        #else
            self
        #endif
    }
}
