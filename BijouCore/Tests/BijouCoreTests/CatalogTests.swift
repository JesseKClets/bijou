import BijouCore
import Foundation
import Testing

private func fixture(_ name: String) throws -> Data {
    let root = URL(filePath: #filePath).appending(path: "../../../../fixtures").standardized
    return try Data(contentsOf: root.appending(path: name))
}

private func address(_ text: String) throws -> AddonAddress { try AddonAddress(pasted: text) }

private let cinemeta = "https://v3-cinemeta.strem.io/manifest.json"

@Test func homeHasFourRowsFromCinemeta() throws {
    let manifest = try Manifest(json: fixture("cinemeta/manifest.json"))
    let rows = CatalogRow.rows(of: manifest, at: try address(cinemeta), for: .home)
    #expect(rows.map(\.title) == ["Popular Films", "Popular Series", "New Films", "New Series"])
    #expect(rows.first?.url.absoluteString == "https://v3-cinemeta.strem.io/catalog/movie/top.json")
    #expect(rows[2].url.absoluteString.hasPrefix("https://v3-cinemeta.strem.io/catalog/movie/year/genre=20"))
}

@Test func filmsAndSeriesShowOnlyTheirOwnKind() throws {
    let manifest = try Manifest(json: fixture("cinemeta/manifest.json"))
    let films = CatalogRow.rows(of: manifest, at: try address(cinemeta), for: .films)
    let series = CatalogRow.rows(of: manifest, at: try address(cinemeta), for: .series)
    #expect(films.map(\.title) == ["Popular", "New", "Featured"])
    #expect(films.allSatisfy { $0.url.path.contains("/movie/") })
    // Rows that need the user's own list of series are left out.
    #expect(series.map(\.title) == ["Popular", "New", "Featured"])
}

@Test func namesInAddressesAreEscaped() throws {
    let json = Data(
        #"{"name":"A","catalogs":[{"type":"movie","id":"a/b|c","extra":[{"name":"genre","isRequired":true,"options":["Sci-Fi & Fun"]}]}]}"#
            .utf8)
    let row = try #require(
        CatalogRow.rows(of: Manifest(json: json), at: address("https://x.test/key|1/manifest.json"), for: .films).first)
    #expect(row.title == "A")
    #expect(row.url.absoluteString.hasSuffix("/catalog/movie/a%2Fb%7Cc/genre=Sci-Fi%20%26%20Fun.json"))
}

@Test func realTitlesHaveLargePosters() throws {
    let titles = try Title.list(json: fixture("cinemeta/movie_top.json"))
    #expect(titles.count == 5)
    #expect(titles.allSatisfy { $0.kind == .film && !$0.name.isEmpty })
    #expect(titles.allSatisfy { $0.poster?.path.hasPrefix("/poster/large/tt") == true })
}

@Test func brokenItemsDoNotCostTheList() throws {
    let json = Data(
        """
        {"metas":[
          {"id":"tt1","type":"movie","name":"Good","poster":"https://p.test/1.jpg"},
          {"id":"tt2","type":"movie"}, 7, null,
          {"id":"tt3","type":"channel","name":"Unknown kind"},
          {"id":"tt4","type":"series","name":"Strange poster","poster":{"a":1}},
          {"id":"tt5","type":"series","name":"Unsafe poster","poster":"file:///etc/passwd"},
          {"id":"tt1","type":"movie","name":"Twice"}
        ]}
        """.utf8)
    let titles = try Title.list(json: json)
    #expect(titles.map(\.name) == ["Good", "Strange poster", "Unsafe poster"])
    #expect(titles.map { $0.poster != nil } == [true, false, false])
}

@Test func strangeManifestsDoNotCrash() throws {
    #expect(throws: (any Error).self) { try Manifest(json: Data("<html>".utf8)) }
    #expect(throws: (any Error).self) { try Title.list(json: Data("{}".utf8)) }
    let odd = try Manifest(json: Data(#"{"catalogs":[{"type":"movie"},{"type":"movie","id":"x","extra":"no"}]}"#.utf8))
    #expect(odd.catalogs.map(\.id) == ["x"])
}
