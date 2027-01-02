import XCTest

/// Presses the buttons of the remote in the simulator. It cannot move a finger over the remote, so the ring and swiping
/// are tested in PlayerRules, and on a real Apple TV.
@MainActor
final class RemoteTests: XCTestCase {
    private let app = XCUIApplication()
    private let remote = XCUIRemote.shared

    private var bar: XCUIElement { app.descendants(matching: .any)["Film position"].firstMatch }
    private var state: String { bar.value as? String ?? "" }
    /// In seconds, from "Paused, 0:05 of 0:16".
    private var position: Int {
        let time = state.split(separator: " ").dropFirst().first?.split(separator: ":").compactMap { Int($0) } ?? []
        return time.reduce(0) { $0 * 60 + $1 }
    }

    override func setUp() async throws { continueAfterFailure = false }

    private func start(_ extra: String...) {
        app.launchArguments =
            [
                "-setupDone", "YES", "-play", "tt0099785", "-addon", "http://localhost:8099/manifest.json",
                "-autoplay", "YES",
            ] + extra
        app.launch()
        wait("the film plays", for: 40) { self.state.hasPrefix("Playing") && self.position > 0 }
    }

    private func wait(_ what: String, for seconds: Double = 4, _ isTrue: @escaping () -> Bool) {
        let end = Date.now.addingTimeInterval(seconds)
        while Date.now < end {
            if isTrue() { return }
            RunLoop.current.run(until: .now.addingTimeInterval(0.1))
        }
        XCTFail("\(what): \(state)")
    }

    private func press(_ button: XCUIRemote.Button) {
        remote.press(button)
        // The same press that shows the controls does not also move the focus.
        RunLoop.current.run(until: .now.addingTimeInterval(0.5))
    }

    func testButtons() {
        start()
        press(.select)
        wait("click pauses") { self.state.hasPrefix("Paused") }
        let before = position
        press(.right)
        wait("right skips 10 seconds") { self.position >= min(before + 9, 15) }
        press(.left)
        wait("left goes back") { self.position <= before + 1 }
        press(.playPause)
        wait("the play button plays") { self.state.hasPrefix("Playing") }
        press(.playPause)
        wait("and pauses, once") { self.state.hasPrefix("Paused") }

        press(.up)
        wait("up goes to Subtitles") { self.app.buttons["Subtitles"].hasFocus }
        press(.select)
        wait("the menu opens") { self.app.buttons["Off"].exists || self.app.staticTexts["Off"].exists }
        press(.menu)
        wait("Back closes the menu only") { !self.app.buttons["Off"].exists && self.app.buttons["Subtitles"].exists }
        press(.menu)
        wait("Back goes to the bar") { self.bar.hasFocus }

        press(.down)
        wait("down goes to Version") { self.app.buttons["Version"].hasFocus }
        press(.select)
        wait("Start Over has the focus") { self.app.buttons["Start Over"].hasFocus }
        press(.menu)
        wait("Back closes Version") { !self.app.buttons["Start Over"].exists && self.app.buttons["Version"].exists }
        press(.select)
        wait("Version opens again") { self.app.buttons["Start Over"].hasFocus }
        press(.select)
        wait("Start Over plays from the beginning") { self.state.hasPrefix("Playing") && self.position < 4 }

        press(.select)
        wait("click pauses again") { self.state.hasPrefix("Paused") }
        press(.menu)
        wait("Back leaves the film") { !self.bar.exists }
    }

    func testControlsHide() {
        start()
        press(.down)
        wait("down shows the controls") { self.app.buttons["Subtitles"].exists }
        XCTAssertTrue(bar.hasFocus)
        wait("they hide after 4 seconds", for: 7) { !self.app.buttons["Subtitles"].exists }
        XCTAssertTrue(state.hasPrefix("Playing") && bar.hasFocus)
    }

    func testScrubbing() {
        start("-player", "scrub")
        wait("the ring moved it") { self.position >= 5 && self.state.hasPrefix("Paused") }
        press(.menu)
        wait("Back cancels, and it plays on") { self.state.hasPrefix("Playing") && self.position < 5 }
        start("-player", "scrub")
        wait("the ring moved it") { self.position >= 5 && self.state.hasPrefix("Paused") }
        let target = position
        press(.select)
        wait("click plays from there") { self.state.hasPrefix("Playing") && self.position >= target }
    }
}
