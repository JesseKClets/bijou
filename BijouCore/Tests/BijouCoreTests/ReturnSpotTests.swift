import Testing

@testable import BijouCore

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

@Test func theJumpCanComeJustAfterTheStart() throws {
    var spot = try #require(ReturnSpot(600))
    #expect(spot.check(position: 600.2, isPlaying: true) == nil)
    #expect(spot.check(position: 0, isPlaying: true) == 600)
}

@Test func theUserMayGoElsewhere() throws {
    var back = try #require(ReturnSpot(600))
    #expect(back.check(position: 590, isPlaying: true) == nil)
    #expect(back.isDone)

    var beginning = try #require(ReturnSpot(600))
    for _ in 0..<10 { #expect(beginning.check(position: 0, isPlaying: false) == nil) }
    #expect(beginning.isDone)
    #expect(beginning.check(position: 0, isPlaying: true) == nil)
}

@Test func itWaitsHoweverLongTheFilmIsPaused() throws {
    var spot = try #require(ReturnSpot(600))
    for _ in 0..<1000 { #expect(spot.check(position: 600, isPlaying: false) == nil) }
    #expect(spot.check(position: 0, isPlaying: true) == 600)
}

@Test func itGivesUpAfterThreeTries() throws {
    var spot = try #require(ReturnSpot(600))
    for _ in 0..<3 { #expect(spot.check(position: 0, isPlaying: true) == 600) }
    #expect(spot.check(position: 0, isPlaying: true) == nil)
    #expect(spot.isDone)
}

@Test func nothingToKeep() throws {
    #expect(ReturnSpot(0) == nil)
    #expect(ReturnSpot(29) == nil)
    #expect(ReturnSpot(.nan) == nil)
    var spot = try #require(ReturnSpot(600))
    #expect(spot.check(position: .nan, isPlaying: true) == nil)
    #expect(!spot.isDone)
}

@Test func onlyChecksInARowAreAChoice() throws {
    var spot = try #require(ReturnSpot(600))
    for _ in 0..<9 { _ = spot.check(position: 300, isPlaying: false) }
    _ = spot.check(position: 600, isPlaying: true)
    _ = spot.check(position: 300, isPlaying: false)
    #expect(!spot.isDone)
}
