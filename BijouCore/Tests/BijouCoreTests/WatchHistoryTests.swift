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
    let text = String(decoding: json, as: UTF8.self)
    let broken = "[null, {\"position\":5}, 7," + text.dropFirst()
    #expect(try WatchHistory(json: Data(broken.utf8)) == history)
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
