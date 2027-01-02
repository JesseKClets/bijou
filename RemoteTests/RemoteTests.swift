import XCTest

/// Presses the buttons of the remote in the simulator. It cannot move a finger over the remote, so the ring and swiping
/// are tested in PlayerRules, and on a real Apple TV.
@MainActor
final class RemoteTests: XCTestCase {
    private let app = XCUIApplication()
    private let remote = XCUIRemote.shared

    private var bar: XCUIElement { app.descendants(matching: .any)["Film position"].firstMatch }
    private var state: String { bar.exists ? bar.value as? String ?? "" : "the player is gone" }
    /// In seconds, from "Paused, 0:05 of 0:16".
    private var position: Int {
        let time = state.split(separator: " ").dropFirst().first?.split(separator: ":").compactMap { Int($0) } ?? []
        return time.reduce(0) { $0 * 60 + $1 }
    }

    override func setUp() async throws { continueAfterFailure = true }

    private func launch(_ arguments: String...) {
        app.launchArguments =
            ["-setupDone", "YES", "-addon", "http://localhost:8099/manifest.json"] + arguments
        app.launch()
    }

    /// A fresh start, straight into a film.
    private func film(_ extra: String...) {
        app.launchArguments =
            [
                "-setupDone", "YES", "-addon", "http://localhost:8099/manifest.json", "-play", "tt0099785",
                "-autoplay", "YES",
            ] + extra
        app.launch()
        wait("the film is there", for: 30) { self.position > 0 }
    }

    /// The clips are short, and a film that ends closes the player.
    private func pausedFilm() {
        film()
        press(.select)
        wait("click pauses") { self.state.hasPrefix("Paused") }
    }

    private func isThere(_ name: String) -> Bool { app.descendants(matching: .any)[name].exists }
    private func hasFocus(_ name: String) -> Bool {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND hasFocus == true", name)).count
            > 0
    }
    private var showsControls: Bool { app.buttons["Subtitles"].exists }

    private func wait(_ what: String, for seconds: Double = 4, _ isTrue: @escaping () -> Bool) {
        let end = Date.now.addingTimeInterval(seconds)
        while Date.now < end {
            if isTrue() { return }
            RunLoop.current.run(until: .now.addingTimeInterval(0.1))
        }
        // The simulator can write on the Mac it runs on.
        let name = what.replacingOccurrences(of: " ", with: "-")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(filePath: "/tmp/remote-\(name).png"))
        try? app.debugDescription.write(toFile: "/tmp/remote-\(name).txt", atomically: true, encoding: .utf8)
        XCTFail("\(what): \(state)")
    }

    private func press(_ button: XCUIRemote.Button) {
        remote.press(button)
        // The same press that shows the controls does not also move the focus.
        RunLoop.current.run(until: .now.addingTimeInterval(0.5))
        XCTAssertEqual(app.state, .runningForeground, "a button left the app")
    }

    /// The last two steps of Back, wherever it began.
    private func backHidesAndLeaves() {
        press(.menu)
        wait("Back hides the controls") { self.bar.exists && !self.showsControls }
        press(.menu)
        wait("Back leaves the film") { !self.bar.exists && self.isThere("1080p · 12 GB") }
    }

    func testPlayAndPause() {
        pausedFilm()
        press(.playPause)
        wait("the play button plays") { self.state.hasPrefix("Playing") }
        press(.playPause)
        wait("and pauses, once") { self.state.hasPrefix("Paused") }
    }

    func testSkipping() {
        pausedFilm()
        let before = position
        press(.right)
        wait("right skips 10 seconds") { self.position >= min(before + 9, 15) }
        press(.left)
        wait("left goes back") { self.position <= before + 1 }
    }

    func testControlsHide() {
        film()
        press(.down)
        wait("down shows the controls") { self.showsControls }
        XCTAssertTrue(bar.hasFocus)
        wait("they hide after 4 seconds", for: 7) { !self.showsControls }
        XCTAssertTrue(state.hasPrefix("Playing") && bar.hasFocus)
    }

    func testBackWithControls() {
        pausedFilm()
        backHidesAndLeaves()
    }

    func testBackWithMenu() {
        pausedFilm()
        press(.up)
        wait("up goes to Subtitles") { self.hasFocus("Subtitles") }
        press(.select)
        wait("the menu opens") { self.isThere("Off") }
        press(.menu)
        wait("Back closes only the menu") { !self.isThere("Off") && self.showsControls }
        backHidesAndLeaves()
    }

    func testBackWithVersion() {
        pausedFilm()
        press(.down)
        wait("down goes to Version") { self.hasFocus("Version") }
        press(.select)
        wait("Start Over has the focus") { self.hasFocus("Start Over") }
        press(.menu)
        wait("Back closes only Version") { !self.isThere("Start Over") && self.showsControls }
        backHidesAndLeaves()
    }

    func testStartOver() {
        pausedFilm()
        press(.right)
        press(.down)
        press(.select)
        wait("Start Over has the focus") { self.hasFocus("Start Over") }
        press(.select)
        wait("it plays from the beginning") { self.state.hasPrefix("Playing") && self.position < 5 }
    }

    func testBackWhileScrubbing() {
        film("-player", "scrub")
        wait("the ring moved it") { self.position >= 5 && self.state.hasPrefix("Paused") }
        press(.menu)
        wait("Back cancels, and it plays on") { self.state.hasPrefix("Playing") && self.position < 5 }
        backHidesAndLeaves()
    }

    func testClickWhileScrubbing() {
        film("-player", "scrub")
        wait("the ring moved it") { self.position >= 5 && self.state.hasPrefix("Paused") }
        let target = position
        press(.select)
        wait("click plays from there") { self.state.hasPrefix("Playing") && self.position >= target }
    }

    func testBackWithOffer() {
        film("-waits", "YES")
        wait("the offer has the focus") { self.hasFocus("Play a Smaller Version") }
        press(.menu)
        wait("Back closes only the offer") { !self.isThere("Play a Smaller Version") && self.bar.exists }
        press(.menu)
        wait("Back leaves the film") { !self.bar.exists && self.isThere("1080p · 12 GB") }
    }

    /// From the title page into a film, and all the way back.
    func testBackOnTheOtherPages() {
        launch("-film", "tt0099785")
        wait("the title page", for: 30) { self.app.buttons["Other Versions"].exists }
        press(.right)
        wait("the button for the list") { self.hasFocus("Other Versions") }
        press(.select)
        wait("the list", for: 15) { self.isThere("1080p · 12 GB") }
        for _ in 0..<6 where !hasFocus("1080p · 12 GB") { press(.down) }
        press(.select)
        wait("the film is there", for: 30) { self.position > 0 }
        press(.select)
        backHidesAndLeaves()
        press(.menu)
        wait("Back goes to the title page") {
            self.app.buttons["Other Versions"].exists && !self.isThere("1080p · 12 GB")
        }
        press(.menu)
        wait("Back goes to Home", for: 8) { !self.app.buttons["Other Versions"].exists && self.isThere("Films") }
        press(.down)
        press(.down)
        wait("down leaves the tab bar") { !self.hasFocus("Home") }
        press(.menu)
        wait("Back on Home goes to the tab bar") { self.hasFocus("Home") }
    }
}
