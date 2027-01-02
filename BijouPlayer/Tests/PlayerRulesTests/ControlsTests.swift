import Foundation
import Testing

@testable import PlayerRules

private func playing(_ mode: Controls.Mode = .hidden) -> Controls {
    var controls = Controls()
    controls.isReady = true
    controls.play(true, at: 0)
    if mode != .hidden { controls.touch(at: 0) }
    if mode == .scrubbing { _ = controls.scrub(byTurning: true, at: 0) }
    if mode == .details { controls.openDetails(at: 0) }
    #expect(controls.mode == mode)
    return controls
}

@Test func nothingButBackWorksWhileLoading() {
    var controls = Controls()
    for button in [Controls.Button.select, .playPause, .left, .right, .up, .down] {
        #expect(controls.press(button, at: 1) == .nothing)
    }
    controls.touch(at: 1)
    #expect(!controls.scrub(byTurning: true, at: 1) && controls.mode == .hidden)
    #expect(controls.press(.back, at: 1) == .exit)
}

@Test func theButtonsOfTheRemote() {
    var controls = playing()
    #expect(controls.press(.right, at: 1) == .skip(10) && controls.mode == .shown)
    #expect(controls.press(.left, at: 1) == .skip(-10))
    #expect(controls.press(.select, at: 1) == .togglePlay && controls.press(.playPause, at: 1) == .togglePlay)
    controls = playing()
    #expect(controls.press(.up, at: 1) == .nothing && controls.mode == .shown)
}

@Test func clickPlaysFromThereAndBackCancels() {
    for button in [Controls.Button.select, .playPause] {
        var controls = playing(.scrubbing)
        #expect(controls.press(button, at: 1) == .playFromHere && controls.mode == .shown)
    }
    var controls = playing(.scrubbing)
    #expect(controls.press(.left, at: 1) == .nudge(-10) && controls.press(.right, at: 1) == .nudge(10))
    #expect(controls.press(.up, at: 1) == .nothing && controls.mode == .scrubbing)
    #expect(controls.press(.back, at: 1) == .cancelScrub && controls.mode == .shown)
}

@Test func theyHideAfterFourSeconds() {
    var controls = playing(.shown)
    controls.tick(at: 3.9)
    #expect(controls.mode == .shown)
    controls.touch(at: 3.9)
    controls.tick(at: 7.8)
    #expect(controls.mode == .shown)
    controls.tick(at: 8)
    #expect(controls.mode == .hidden)
}

@Test func theyStayWhenTheyAreNeeded() {
    for mode in [Controls.Mode.scrubbing, .details] {
        var controls = playing(mode)
        controls.tick(at: 100)
        #expect(controls.mode == mode)
    }
    var controls = playing(.shown)
    controls.isMenuOpen = true
    controls.tick(at: 100)
    #expect(controls.mode == .shown)
    // Four seconds after the menu, and not at once.
    controls.isMenuOpen = false
    controls.tick(at: 103)
    #expect(controls.mode == .shown)
    controls.tick(at: 104)
    #expect(controls.mode == .hidden)
}

@Test func aPausedFilmShowsThem() {
    var controls = playing()
    controls.play(false, at: 50)
    controls.tick(at: 500)
    #expect(controls.mode == .shown)
    controls.play(true, at: 501)
    controls.tick(at: 504)
    #expect(controls.mode == .shown)
    controls.tick(at: 505)
    #expect(controls.mode == .hidden)
}

@Test(arguments: [true, false])
func backDoesOneThingAtATime(isPlaying: Bool) {
    var controls = playing(.details)
    controls.play(isPlaying, at: 1)
    controls.hasOffers = true
    #expect(controls.press(.back, at: 1) == .nothing && controls.mode == .shown)
    #expect(controls.scrub(byTurning: true, at: 1) == true)
    #expect(controls.press(.back, at: 1) == .cancelScrub && controls.mode == .shown)
    #expect(controls.press(.back, at: 1) == .closeOffers && controls.mode == .shown)
    controls.hasOffers = false
    #expect(controls.press(.back, at: 1) == .nothing && controls.mode == .hidden)
    controls.tick(at: 2)
    #expect(controls.press(.back, at: 2) == .exit)
}

@Test func theEndMakesRoomForTheNextEpisode() {
    for mode in [Controls.Mode.shown, .details, .scrubbing] {
        var controls = playing(mode)
        controls.end()
        #expect(controls.mode == .hidden)
        #expect(controls.press(.select, at: 1) == .nothing && controls.press(.back, at: 1) == .exit)
    }
}

@Test func aSwipeOverAPlayingFilmOnlyShowsThem() {
    var controls = playing()
    #expect(!controls.scrub(byTurning: false, at: 1) && controls.mode == .shown)
    #expect(controls.scrub(byTurning: false, at: 1) && controls.mode == .scrubbing)
    controls = playing()
    #expect(controls.scrub(byTurning: true, at: 1) == true)
    for mode in [Controls.Mode.details, .scrubbing] {
        controls = playing(mode)
        #expect(!controls.scrub(byTurning: true, at: 1) && controls.mode == mode)
    }
    controls = playing(.shown)
    controls.isMenuOpen = true
    #expect(controls.scrub(byTurning: true, at: 1) == false)
}

@Test func onePressThatArrivesTwiceCountsOnce() {
    var filter = PressFilter()
    #expect(filter.accepts(.button, at: 1) && !filter.accepts(.system, at: 1.1))
    #expect(filter.accepts(.button, at: 1.3) == true)
    #expect(filter.accepts(.system, at: 2) && !filter.accepts(.button, at: 2.1) && filter.accepts(.button, at: 3))
}

@Test func rememberedSubtitlesComeFromTheVideoFirst() {
    let english = Language(known: "en")
    let file = SubtitleSource(url: .init(string: "https://a.example/1")!, language: english, name: "WEB")
    var tracks = Tracks()
    tracks.files = [SubtitleSources(language: english, files: [file])]
    let choice = TrackChoice(subtitles: .init(language: english))
    #expect(tracks.remembered(choice) == .file(file))
    #expect(tracks.remembered(TrackChoice(subtitles: .init(language: english, isForced: true))) == nil)
    tracks.subtitles = [MediaTrack(id: 4, language: english), MediaTrack(id: 5, language: nil)]
    #expect(tracks.remembered(choice) == .track(4))
    for choice in [TrackChoice(), TrackChoice(subtitles: .off)] { #expect(tracks.remembered(choice) == nil) }
    #expect(tracks.choice(for: .track(4)) == .init(language: english) && tracks.choice(for: .off) == .off)
    #expect(tracks.choice(for: .track(5)) == nil && tracks.choice(for: .track(99)) == nil)
}
