import Foundation
import Testing

@testable import BijouCore

private func fixture(_ name: String) throws -> Data {
    let root = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../fixtures")
    return try Data(contentsOf: root.appending(path: name + ".json"))
}

@Test func subtitleFileNamesAreShort() throws {
    func names(_ releases: String...) throws -> [String] {
        let files = releases.enumerated().map {
            #"{"id":"\#($0)","url":"https://a.example/\#($0)","lang":"eng","subtitleFileName":"\#($1)"}"#
        }
        let json = #"{"subtitles":[\#(files.joined(separator: ","))]}"#
        return SubtitleFile.named(try SubtitleFile.list(json: Data(json.utf8))).map(\.name)
    }
    #expect(
        try names(
            "Home.Alone.1990.720p.BluRay.x264-SiNNERS.srt", "Show.S01E02.WEB.srt", "home_alone.srt", "Film (1990).srt")
            == ["720p BluRay x264-SiNNERS", "WEB", "home alone", "Film (1990)"])
    #expect(try names("A.1990.WEB.srt", "B.1990.WEB.srt") == ["WEB", "WEB (2)"])
    #expect(try names("Home.Alone.1990.en.srt") == ["Home Alone 1990 en"])
    let long = "Show.S01E02.The.Long.Episode.Title.1080p.WEB-DL.DDP5.1.H.264-"
    let both = try names(long + "NTb.srt", long + "FLUX.srt", long + "FLUX.srt")
    #expect(both[0].hasSuffix("-NTb") && both[1].hasSuffix("-FLUX") && Set(both).count == 3)
    #expect(both.allSatisfy { $0.count <= MediaTrack.longest })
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
