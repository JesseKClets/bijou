import Testing

@testable import PlayerRules

@Test func aFilmThatStartsOverGoesBack() throws {
    var spot = try #require(ReturnSpot(600))
    #expect(spot.check(position: 600, isPlaying: false) == nil)
    #expect(spot.check(position: 0.1, isPlaying: true) == 600)
    #expect(spot.check(position: 600, isPlaying: true) == nil)
    #expect(!spot.isDone)
    #expect(spot.check(position: 603.5, isPlaying: true) == nil)
    #expect(spot.isDone)
    // From here on the beginning is the user's choice.
    #expect(spot.check(position: 0, isPlaying: true) == nil)
}

@Test(arguments: [false, true]) func pausedAtTheBeginningForTwentySeconds(looksRightAtFirst: Bool) throws {
    var spot = try #require(ReturnSpot(600))
    if looksRightAtFirst { #expect(spot.check(position: 600, isPlaying: false) == nil) }
    for _ in 0..<200 { #expect(spot.check(position: 0, isPlaying: false) == nil) }
    #expect(!spot.isDone)
    #expect(spot.check(position: 0, isPlaying: true) == 600)
}

@Test func neverAtTheRightSpotGoesBackFromAnywhere() throws {
    var spot = try #require(ReturnSpot(600))
    for _ in 0..<200 { _ = spot.check(position: 300, isPlaying: false) }
    #expect(spot.check(position: 300, isPlaying: true) == 600)
}

@Test func theJumpCanComeJustAfterTheStart() throws {
    var spot = try #require(ReturnSpot(600))
    #expect(spot.check(position: 600.2, isPlaying: true) == nil)
    #expect(spot.check(position: 0, isPlaying: true) == 600)
}

@Test func theUserMayGoElsewhere() throws {
    var playing = try #require(ReturnSpot(600))
    _ = playing.check(position: 600, isPlaying: true)
    #expect(playing.check(position: 300, isPlaying: true) == nil)
    #expect(playing.isDone)

    var paused = try #require(ReturnSpot(600))
    _ = paused.check(position: 600, isPlaying: false)
    for _ in 0..<10 { #expect(paused.check(position: 300, isPlaying: false) == nil) }
    #expect(paused.isDone)
}

@Test func onlyChecksInARowAreAChoice() throws {
    var spot = try #require(ReturnSpot(600))
    _ = spot.check(position: 600, isPlaying: false)
    for _ in 0..<9 { _ = spot.check(position: 300, isPlaying: false) }
    _ = spot.check(position: 600, isPlaying: false)
    _ = spot.check(position: 300, isPlaying: false)
    #expect(!spot.isDone)
}

@Test func itGivesUpAfterThreeTries() throws {
    var spot = try #require(ReturnSpot(600))
    for _ in 0..<3 { #expect(spot.check(position: 0, isPlaying: true) == 600) }
    #expect(spot.check(position: 0, isPlaying: true) == nil)
    #expect(spot.isDone)
}

@Test func leavingAgainKeepsTheRightSpot() throws {
    var spot = try #require(ReturnSpot(600))
    #expect(spot.next(leavingAt: 0) == 600)
    #expect(spot.next(leavingAt: 40) == 600)
    _ = spot.check(position: 600, isPlaying: true)
    #expect(spot.next(leavingAt: 602) == 602)
    #expect(spot.next(leavingAt: 0) == 600)
}

@Test func nothingToKeep() throws {
    #expect(ReturnSpot(0) == nil)
    #expect(ReturnSpot(29) == nil)
    #expect(ReturnSpot(.nan) == nil)
    var spot = try #require(ReturnSpot(600))
    #expect(spot.check(position: .nan, isPlaying: true) == nil)
    #expect(!spot.isDone)
}
