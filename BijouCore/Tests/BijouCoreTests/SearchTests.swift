import Foundation
import Testing

@testable import BijouCore

private func manifest(_ catalogs: String) throws -> Manifest {
    try Manifest(json: Data(#"{"name":"A","resources":["catalog"],"catalogs":[\#(catalogs)]}"#.utf8))
}

private let address = try! AddonAddress(pasted: "https://a.example/key/manifest.json")

@Test func cinemetaSearchesFilmsAndSeries() throws {
    let file = URL(filePath: #filePath).appending(path: "../../../../fixtures/cinemeta/manifest.json").standardized
    let cinemeta = try Manifest(json: Data(contentsOf: file))
    let searches = TitleSearch.all(of: cinemeta, at: address, for: "spider-man: no é/?")
    #expect(searches.map(\.kind) == [.film, .series])
    #expect(
        searches[0].url.absoluteString
            == "https://a.example/key/catalog/movie/top/search=spider-man%3A%20no%20%C3%A9%2F%3F.json")
}

@Test func onlyCatalogsThatCanBeSearchedAreAsked() throws {
    let addon = try manifest(
        """
        {"type":"movie","id":"plain"},
        {"type":"movie","id":"ok","extra":[{"name":"search","isRequired":true}]},
        {"type":"tv","id":"channels","extra":[{"name":"search"}]},
        {"type":"series","id":"more","extra":[{"name":"genre","isRequired":true,"options":["Drama"]},{"name":"search"}]},
        {"type":"series","id":"impossible","extra":[{"name":"user","isRequired":true},{"name":"search"}]}
        """)
    let paths = TitleSearch.all(of: addon, at: address, for: "home").map(\.url.path)
    #expect(
        paths == ["/key/catalog/movie/ok/search=home.json", "/key/catalog/series/more/search=home&genre=Drama.json"])
}

@Test func shortOrEmptyTextIsNotSearched() {
    for text in ["", "  ", "a", " a\n"] { #expect(TitleSearch.query(text) == nil) }
    #expect(TitleSearch.query("  home \n alone ") == "home alone")
    #expect(TitleSearch.query("up") == "up")
}

@Test func everyTitleIsFoundOnce() {
    func title(_ id: String, _ kind: TitleKind = .film) -> Title { Title(id: id, kind: kind, name: id) }
    let results = SearchResults([[title("1"), title("2")], [title("s", .series)], [title("2"), title("3")]])
    #expect(results.films.map(\.id) == ["1", "2", "3"])
    #expect(results.series.map(\.id) == ["s"])
    #expect(SearchResults([[title("1"), title("1", .series)]]).series.map(\.id) == ["1"])
    #expect(SearchResults([[], []]).isEmpty)
    #expect(SearchResults([(0..<100).map { title("\($0)") }]).films.count == SearchResults.limit)
}
