import Foundation
import Testing

@testable import BijouCore

private func fixture(_ name: String) throws -> Data {
    let root = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../fixtures")
    return try Data(contentsOf: root.appending(path: name + ".json"))
}

@Test func languagesAreTheSameHoweverTheyAreWritten() {
    for text in ["en", "eng", "ENG", "en-US", " en_GB "] { #expect(Language(text)?.code == "en") }
    for text in ["nl", "nld", "dut"] { #expect(Language(text)?.name == "Dutch") }
    #expect(Language("pob")?.name == "Portuguese")
    #expect(Language("ger") == Language("de"))
    for text in [nil, "", "und", "English", "1", "e n", "éé"] { #expect(Language(text) == nil) }
}

@Test func labelsSayEverythingOnce() {
    let english = Language("en")
    func label(_ title: String?, sound: String? = nil, forced: Bool = false, hearing: Bool = false) -> String {
        MediaTrack(
            id: 1, language: english, title: title, sound: sound, isForced: forced, isHearingImpaired: hearing
        ).label
    }
    #expect(label(nil, sound: "Dolby 5.1") == "English · Dolby 5.1")
    #expect(label("English", sound: "Dolby 5.1") == "English · Dolby 5.1")
    #expect(label("eng") == "English")
    #expect(label("English (Forced)", forced: true) == "English (Forced)")
    #expect(label("SDH", hearing: true) == "English · SDH")
    #expect(label(" Director's Cut ") == "English · Director's Cut")
    #expect(MediaTrack(id: 1, language: nil, title: "Signs").label == "Signs")
    #expect(MediaTrack(id: 1, language: nil, title: " ", isCommentary: true).label == "Unknown · Commentary")
}

@Test func theRememberedSubtitlesAreFound() {
    let dutch = Language("nl")
    let tracks = [
        MediaTrack(id: 2, language: dutch, isForced: true), MediaTrack(id: 3, language: dutch, isHearingImpaired: true),
        MediaTrack(id: 4, language: dutch), MediaTrack(id: 5, language: Language("en")),
    ]
    func found(_ subtitles: TrackChoice.Subtitles?, _ tracks: [MediaTrack]) -> Int? {
        TrackChoice(subtitles: subtitles).subtitles(in: tracks)?.id
    }
    #expect(found(.init(language: dutch), tracks) == 4)
    #expect(found(.init(language: dutch, isForced: true), tracks) == 2)
    #expect(found(.init(language: dutch, isHearingImpaired: true), tracks) == 3)
    #expect(found(.init(language: dutch), Array(tracks[...1])) == 3)
    // Full subtitles were wanted, and these show only a few lines.
    #expect(found(.init(language: dutch), [tracks[0]]) == nil)
    #expect(found(.init(language: Language("fr")), tracks) == nil)
    #expect(found(.off, tracks) == nil)
    #expect(found(nil, tracks) == nil)
}

@Test func choicesAreRememberedPerTitle() throws {
    var memory = TrackMemory()
    let choice = TrackChoice(audio: Language("en"), subtitles: .init(language: Language("nl")))
    memory.remember(choice, for: "tt1")
    memory.remember(TrackChoice(subtitles: .off), for: "tt2")
    memory = try TrackMemory(json: memory.json())
    #expect(memory.choice(for: "tt1") == choice)
    #expect(memory.choice(for: "tt2").subtitles == .off)
    #expect(memory.choice(for: "tt3") == TrackChoice())
    for number in 0..<300 { memory.remember(choice, for: "x\(number)") }
    #expect(memory.entries.count == TrackMemory.limit)
    #expect(memory.choice(for: "tt1") == TrackChoice())
    #expect(throws: (any Error).self) { try TrackMemory(json: Data("{}".utf8)) }
    #expect(try TrackMemory(json: Data(#"[1,{"title":"a","choice":{"audio":"?"}}]"#.utf8)).entries.isEmpty)
}

@Test func subtitleFilesAreSortedByLanguageAndMatch() throws {
    let files = try SubtitleFile.list(json: fixture("subtitles/home-alone"))
    let groups = SubtitleGroup.groups(
        files, for: "Torrentio 720p Home.Alone.1990.720p.BluRay.x264-SiNNERS.mkv", preferring: [Language("nl")!])
    #expect(groups.map(\.language.name) == ["Dutch", "English", "Greek", "Portuguese"])
    #expect(groups.allSatisfy { $0.files.count <= 5 })
    #expect(groups[1].files[0].release?.contains("SiNNERS") == true)
}

@Test func brokenSubtitleFilesAreLeftOut() throws {
    let json = """
        {"subtitles":[{"url":"https://a.example/1","lang":"eng"},{"url":"https://a.example/1","lang":"eng"},
        {"lang":"eng"},{"url":"file:///etc/passwd","lang":"eng"},{"url":"https://a.example/2","lang":5},7]}
        """
    let files = try SubtitleFile.list(json: Data(json.utf8))
    #expect(files.map(\.url.path) == ["/1"])
    #expect(SubtitleGroup.groups(files + files, for: "", preferring: []).map(\.files.count) == [1])
    #expect(throws: (any Error).self) { try SubtitleFile.list(json: Data("[]".utf8)) }
}

@Test func theFileNameOfAStreamIsKept() throws {
    let json =
        #"{"streams":[{"name":"A","url":"https://a.example/v","behaviorHints":{"filename":"F.mkv","proxyHeaders":3}}]}"#
    #expect(try StreamList(json: Data(json.utf8)).streams.first?.version == "F.mkv A")
}
