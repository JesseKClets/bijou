import BijouCore
import Foundation
import Testing

private func fixture(_ name: String) throws -> Data {
    let root = URL(filePath: #filePath).appending(path: "../../../../fixtures").standardized
    return try Data(contentsOf: root.appending(path: name))
}

@Test func aFilmHasFactsAndNoSeasons() throws {
    let film = try TitleDetails(json: fixture("cinemeta/meta_film.json"))
    #expect(film.name == "Home Alone")
    #expect(film.facts == ["1990", "103 min", "Comedy, Family", "IMDb 7.8"])
    #expect(film.background != nil)
    #expect(film.seasons.isEmpty)
    #expect(Playable(film: film.title).id == "tt0099785")
}

@Test func aSeriesHasSeasonsWithSpecialsLast() throws {
    let series = try TitleDetails(json: fixture("cinemeta/meta_series.json"))
    #expect(series.seasons.map(\.name) == ["Season 1", "Season 2", "Specials"])
    let second = try #require(series.seasons.first?.episodes.last)
    #expect(second.id == "tt0944947:1:2")
    #expect(second.number == 2)
    #expect(second.released != nil)
    #expect(Playable(second, of: series.title).name == "Game of Thrones, Season 1, Episode 2")
}

@Test func strangeEpisodesDoNotCostTheSeries() throws {
    let json = """
        {"meta":{"id":"x1","type":"series","name":"Odd","releaseInfo":2024,"imdbRating":"","genre":["Drama",5],
         "background":"file:///etc/passwd","videos":[
          {"id":"x1:1:2","season":"1","episode":"2","title":"Second","released":"2024-01-02T00:00:00Z"},
          {"id":"x1:1:1","season":1,"number":1,"released":"soon"},
          {"id":"x1:1:1","season":1,"number":1,"name":"Twice"},
          {"id":"x1:1:3","season":1}, {"season":1,"episode":4}, null]}}
        """
    let series = try TitleDetails(json: Data(json.utf8))
    #expect(series.facts == ["2024", "Drama"])
    #expect(series.background == nil)
    #expect(series.seasons.count == 1)
    #expect(series.seasons.first?.episodes.map(\.name) == ["Episode 1", "Second"])
}

@Test func episodesKnowWhetherTheyAreOut() throws {
    let json = """
        {"meta":{"id":"x","type":"series","name":"X","videos":[
         {"id":"x:1:1","season":1,"episode":1,"released":"2030-01-01T00:00:00.000Z"},{"id":"x:1:2","season":1,"episode":2}]}}
        """
    let episodes = try #require(TitleDetails(json: Data(json.utf8)).seasons.first).episodes
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    #expect(episodes.map { $0.isOut(now: now) } == [false, true])
}

@Test(arguments: [#"{"meta":null}"#, #"{"meta":{}}"#, "{}", #"{"meta":{"id":"a","type":"tv","name":"Live"}}"#])
func missingDetailsAreAnError(json: String) {
    #expect(throws: (any Error).self) { try TitleDetails(json: Data(json.utf8)) }
}

@Test func thePosterCanComeFromTheRow() throws {
    let row = Title(id: "x", kind: .film, name: "Old name", poster: URL(string: "https://a.example/row"))
    let without = try TitleDetails(json: Data(#"{"meta":{"id":"x","type":"movie","name":"X"}}"#.utf8))
    #expect(without.title(from: row).poster == row.poster)
    #expect(without.title(from: row).name == "X")
    let own = #"{"meta":{"id":"x","type":"movie","name":"X","poster":"https://a.example/own"}}"#
    #expect(try TitleDetails(json: Data(own.utf8)).title(from: row).poster?.lastPathComponent == "own")
}
