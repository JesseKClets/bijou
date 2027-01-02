import BijouCore
import Foundation
import Testing

private let film = Playable(
    film: Title(id: "tt1", kind: .film, name: "Film", poster: URL(string: "https://a.example/p")))
private func time(_ seconds: Double) -> Date { Date(timeIntervalSince1970: seconds) }

private func episode(_ number: Int) throws -> Playable {
    let json =
        #"{"meta":{"id":"tt2","type":"series","name":"Show","videos":[{"id":"tt2:1:\#(number)","season":1,"episode":\#(number)}]}}"#
    let series = try TitleDetails(json: Data(json.utf8))
    return Playable(try #require(series.seasons.first?.episodes.first), of: series.title)
}

@Test func aFilmResumesWhereItStopped() {
    var history = WatchHistory()
    history.record(film, position: 1200, duration: 6000, now: time(1))
    history.record(film, position: 1500, duration: 6000, now: time(2))
    #expect(history.position(of: film) == 1500)
    #expect(history.unfinished.map(\.progress) == [0.25])
}

@Test func theFirstMinuteAndTheCreditsAreNotKept() {
    var history = WatchHistory()
    history.record(film, position: 59, duration: 6000, now: time(1))
    #expect(history.entries.isEmpty)
    history.record(film, position: 3000, duration: 6000, now: time(2))
    // The player says 0 for a moment while it starts.
    history.record(film, position: 0, duration: 6000, now: time(3))
    #expect(history.position(of: film) == 3000)
    history.record(film, position: 5700, duration: 6000, now: time(4))
    #expect(history.entries.isEmpty)
}

@Test func aShortClipInsteadOfTheFilmChangesNothing() {
    var history = WatchHistory()
    history.record(film, position: 3000, duration: 6000, now: time(1))
    history.record(film, position: 90, duration: 90, now: time(2))
    #expect(history.position(of: film) == 3000)
}

@Test(arguments: [(Double.nan, 6000.0), (100, .nan), (.infinity, 6000), (100, 0), (100, -5), (-100, 6000)])
func strangeTimesAreIgnored(position: Double, duration: Double) {
    var history = WatchHistory()
    history.record(film, position: position, duration: duration, now: time(1))
    #expect(history.entries.isEmpty)
}

@Test func aSeriesAppearsOnceWithItsLastEpisode() throws {
    var history = WatchHistory()
    let (first, second) = (try episode(1), try episode(2))
    history.record(first, position: 600, duration: 3000, now: time(1))
    history.record(film, position: 600, duration: 6000, now: time(2))
    history.record(second, position: 700, duration: 3000, now: time(3))
    #expect(history.unfinished.map(\.playable) == [second, film])
    #expect(history.unfinished.first?.playable.name == "Show, Season 1, Episode 2")
    #expect(history.position(of: first) == 600)
    history.remove("tt2")
    #expect(history.entries.map(\.playable) == [film])
}

@Test func savedHistorySurvivesBrokenEntries() throws {
    var history = WatchHistory()
    history.record(film, position: 600, duration: 6000, now: time(1))
    history.record(try episode(1), position: 700, duration: 3000, now: time(2))
    let json = try history.json()
    #expect(try WatchHistory(json: json) == history)
    // Also the way it was saved until v0.0.13.
    for json in [json, try JSONEncoder().encode(history.entries)] {
        let text = String(decoding: json, as: UTF8.self)
        let start = try #require(text.firstRange(of: "[{"))
        let broken = text.replacingCharacters(in: start, with: "[null, {\"position\":5}, 7, {")
        #expect(try WatchHistory(json: Data(broken.utf8)) == history)
    }
    #expect(throws: (any Error).self) { try WatchHistory(json: Data("{".utf8)) }
}

@Test func onlyTheNewestAreKept() {
    var history = WatchHistory()
    for number in 0..<250 {
        let other = Playable(film: Title(id: "tt\(number)", kind: .film, name: "Film"))
        history.record(other, position: 600, duration: 6000, now: time(Double(number)))
    }
    #expect(history.entries.count == 200)
    #expect(history.entries.first?.id == "tt249")
}

private let show = try! TitleDetails(
    json: Data(
        #"""
        {"meta":{"id":"tt2","type":"series","name":"Show","videos":[
        {"id":"tt2:0:1","season":0,"episode":1},{"id":"tt2:1:1","season":1,"episode":1,"overview":"It starts."},
        {"id":"tt2:1:2","season":1,"episode":2},{"id":"tt2:2:1","season":2,"episode":1},
        {"id":"tt2:2:2","season":2,"episode":2,"released":"2030-01-01T00:00:00.000Z"}]}}
        """#.utf8))

private func watch(_ history: inout WatchHistory, _ id: String, _ position: Double, at when: Double) throws {
    let episode = try #require(show.seasons.flatMap(\.episodes).first { $0.id == id })
    history.record(Playable(episode, of: show.title), position: position, duration: 3000, now: time(when))
}

@Test func aSeriesOpensWhereTheUserIs() throws {
    var history = WatchHistory()
    func current() -> String? { history.current(in: show, now: time(100))?.id }
    #expect(current() == "tt2:1:1")
    try watch(&history, "tt2:1:1", 1000, at: 1)
    #expect(current() == "tt2:1:1")
    try watch(&history, "tt2:1:1", 2990, at: 2)
    #expect(current() == "tt2:1:2")
    try watch(&history, "tt2:1:2", 2990, at: 3)
    #expect(current() == "tt2:2:1")
    // The one after it is not out yet.
    try watch(&history, "tt2:2:1", 2990, at: 4)
    #expect(current() == "tt2:2:1")
    // Specials are not part of the story.
    try watch(&history, "tt2:0:1", 2990, at: 5)
    #expect(current() == "tt2:0:1")
    #expect(history.current(in: show, now: Date(timeIntervalSince1970: 2_000_000_000))?.id == "tt2:0:1")
}

@Test func finishedEpisodesAreRemembered() throws {
    var history = WatchHistory()
    try watch(&history, "tt2:1:1", 2990, at: 1)
    #expect(history.isFinished("tt2:1:1"))
    #expect(!history.isFinished("tt2:1:2"))
    history = try WatchHistory(json: history.json())
    #expect(history.isFinished("tt2:1:1"))
    // Watching it again shows the bar.
    try watch(&history, "tt2:1:1", 900, at: 2)
    #expect(!history.isFinished("tt2:1:1"))
    // Removing it from Continue Watching does not forget that it was watched.
    history.remove("tt2")
    #expect(history.isFinished("tt2:1:1"))
}

@Test func theHistoryOfOlderVersionsIsKept() throws {
    var history = WatchHistory()
    history.record(film, position: 600, duration: 6000, now: time(1))
    let old = try JSONEncoder().encode(history.entries)
    #expect(try WatchHistory(json: old) == history)
}

@Test func picturesAreNotSaved() throws {
    var history = WatchHistory()
    var playable = film
    playable.picture = URL(string: "https://a.example/secret-key/picture")
    history.record(playable, position: 600, duration: 6000, now: time(1))
    #expect(!String(decoding: try history.json(), as: UTF8.self).contains("secret"))
}

@Test func anEpisodeHasItsOwnStory() {
    #expect(show.seasons.first?.episodes.map(\.description) == ["It starts.", nil])
}

@Test func theNextEpisodeComesAtTheCredits() {
    #expect(WatchHistory.isAtEnd(2850, of: 3000))
    #expect(!WatchHistory.isAtEnd(2800, of: 3000))
    for (position, duration) in [(0.0, 0.0), (.nan, 3000), (10, .infinity), (10, -5)] {
        #expect(!WatchHistory.isAtEnd(position, of: duration))
    }
}
