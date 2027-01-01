import BijouCore
import Foundation
import Testing

@Test(arguments: [
    ("https://a.test/manifest.json", "https://a.test/manifest.json"),
    ("  stremio://a.test/key/manifest.json \n", "https://a.test/key/manifest.json"),
    ("STREMIO://a.test/manifest.json", "https://a.test/manifest.json"),
    ("https://a.test/configure", "https://a.test/manifest.json"),
    ("https://a.test/key=1/configure/", "https://a.test/key=1/manifest.json"),
    ("https://a.test", "https://a.test/manifest.json"),
    ("a.test/key/manifest.json", "https://a.test/key/manifest.json"),
    ("https://a.test/sort=x|torbox=k y/manifest.json", "https://a.test/sort=x%7Ctorbox=k%20y/manifest.json"),
    ("https://a.test/a%7Cb|c/manifest.json", "https://a.test/a%7Cb%7Cc/manifest.json"),
    ("https://a.test/100%/manifest.json", "https://a.test/100%25/manifest.json"),
    ("https://a.test/{\"k\":1}/manifest.json", "https://a.test/%7B%22k%22:1%7D/manifest.json"),
    ("https://a.test/long\nkey/manifest.json", "https://a.test/longkey/manifest.json"),
    ("https://a.test/manifest.json?token=x#top", "https://a.test/manifest.json?token=x"),
    ("a.test/url=https://b.test/manifest.json", "https://a.test/url=https://b.test/manifest.json"),
    ("http://Localhost:7000", "http://Localhost:7000/manifest.json"),
    ("http://192.168.1.5:7000/manifest.json", "http://192.168.1.5:7000/manifest.json"),
])
func pastedLinksAreCleanedUp(pasted: String, clean: String) throws {
    #expect(try AddonAddress(pasted: pasted).url.absoluteString == clean)
}

@Test(arguments: [
    "", "  \n", "hello", "Not a link.", "manifest.json", "https://configure", "ftp://a.test/manifest.json",
    "file:///etc/passwd", "https://", "javascript:alert(1)",
])
func otherTextIsRefused(text: String) {
    #expect(throws: AddonAddress.Problem.self) { try AddonAddress(pasted: text) }
}

@Test func keysAreNotShown() throws {
    let address = try AddonAddress(pasted: "https://user:pass@a.test/torbox=SECRET/manifest.json?token=SECRET")
    #expect(address.hidden == "a.test")
}

@Test func requestsKeepKeyAndQuery() throws {
    let address = try AddonAddress(pasted: "https://a.test/k|1/manifest.json?t=2")
    let url = address.request("stream", type: "series", id: "tt0944947:1:2")
    #expect(url?.absoluteString == "https://a.test/k%7C1/stream/series/tt0944947%3A1%3A2.json?t=2")
}

@Test func manifestRulesDecideWhoIsAsked() throws {
    let json = """
        {"name":" Streams ","types":["movie","series"],"idPrefixes":["tt"],"logo":5,
         "behaviorHints":{"configurationRequired":true},
         "resources":["meta",{"name":"stream","types":["series"],"idPrefixes":["tt","kitsu:"]},7]}
        """
    let manifest = try Manifest(json: Data(json.utf8))
    #expect(manifest.name == "Streams")
    #expect(manifest.needsSetup)
    #expect(manifest.logo == nil)
    #expect(manifest.summary == "Streams, Details")
    #expect(manifest.offers("meta", type: "movie", id: "tt1"))
    #expect(!manifest.offers("meta", type: "movie", id: "kitsu:1"))
    #expect(manifest.offers("stream", type: "series", id: "kitsu:1:2"))
    #expect(!manifest.offers("stream", type: "movie", id: "tt1"))
    #expect(!manifest.offers("subtitles", type: "movie", id: "tt1"))
}

@Test func otherJSONIsNotAManifest() {
    #expect(throws: (any Error).self) { try Manifest(json: Data(#"{"name":"Something else"}"#.utf8)) }
}

@Test func addonListSurvivesSavingAndBrokenEntries() throws {
    let first = Addon(address: try AddonAddress(pasted: "https://a.test/k|1/manifest.json"), name: "A")
    let second = Addon(address: try AddonAddress(pasted: "https://b.test/manifest.json"), name: "B")
    var list = AddonList()
    list.add(first)
    list.add(second)
    list.add(Addon(address: first.address, name: "A2"))
    #expect(list.addons.map(\.name) == ["A2", "B"])
    #expect(try AddonList(json: list.json()) == list)
    list.remove(second.id)
    #expect(list.addons.map(\.name) == ["A2"])

    let damaged = Data(#"[{"address":"https://a.test","name":"A"},{"address":""},3]"#.utf8)
    #expect(try AddonList(json: damaged).addons.map(\.name) == ["A"])
}

@Test func otherAddonsGetLessRoomOnHome() throws {
    let catalogs = (1...5).map { #"{"type":"movie","id":"c\#($0)","name":"C\#($0)"}"# }.joined(separator: ",")
    let manifest = try Manifest(json: Data("{\"catalogs\":[\(catalogs)]}".utf8))
    let address = try AddonAddress(pasted: "https://a.test")
    #expect(CatalogRow.rows(of: manifest, at: address, for: .home, isMain: false).count == 2)
    #expect(CatalogRow.rows(of: manifest, at: address, for: .films, isMain: false).count == 5)
}
