import BijouCore
import Foundation
import Testing

@Test func onlyDirectLinksArePlayable() throws {
    let root = URL(filePath: #filePath).appending(path: "../../../../fixtures").standardized
    let list = try StreamList(json: Data(contentsOf: root.appending(path: "streams/mixed.json")))
    #expect(list.streams.map(\.name) == ["[TB+] Torrentio · 1080p", "Server", "Stream"])
    #expect(list.torrents == 1)
    #expect(list.streams.first?.url.absoluteString == "https://addon.example/resolve/KEY/some%20film.mkv")
    #expect(list.streams.map(\.details) == ["Some.Film.1080p.DDP5.1.mkv\n💾 8.1 GB", "At home", nil])
    #expect(list.streams.map(\.headers) == [[:], ["User-Agent": "Test"], [:]])
    #expect(Set(list.streams.map(\.id)).count == 3)
}

@Test func anEmptyAnswerIsNotAnError() throws {
    let list = try StreamList(json: Data(#"{"streams":[]}"#.utf8))
    #expect(list.streams.isEmpty && list.torrents == 0)
}

@Test(arguments: ["", "{}", #"{"streams":null}"#, "<html>"])
func aBrokenStreamAnswerIsAnError(json: String) {
    #expect(throws: (any Error).self) { try StreamList(json: Data(json.utf8)) }
}

@Test(arguments: [
    ("ac3", 6, "Dolby Digital 5.1"), ("eac3", 8, "Dolby Digital Plus 7.1"), ("truehd", 8, "TrueHD 7.1"),
    ("dts", 6, "DTS 5.1"),
    ("aac", 2, "AAC Stereo"), ("aac", 6, "AAC 5.1"), ("pcm_s16le", 1, "Mono"), ("wmav2", 6, "5.1"), ("wmav2", 0, ""),
])
func soundFormatsHaveShortNames(codec: String, channels: Int, label: String) {
    #expect(SoundFormat.label(codec: codec, channels: channels) == label)
}
