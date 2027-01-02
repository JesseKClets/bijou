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

@Test(
    arguments: [
        ("en", "Atmos", "Dolby 10 channels", "English - Dolby Atmos 10 channels"),
        ("en", "Atmos", "Dolby", "English - Dolby Atmos"),
        (nil, "HE", "5.1", "Hebrew - 5.1"), ("en", "HE-AAC", "5.1", "English - 5.1"),
        ("en", "ENG (dca)", "DTS 5.1", "English - DTS 5.1"), ("en", "ENG (pgssub)", nil, "English"),
        ("en", "ENG (mov_text)", nil, "English"), (nil, "Track 12 (subrip)", nil, "Unknown"),
        ("hi", "HI (aac)", "5.1", "Hindi - 5.1"), ("hi", "HI", "Stereo", "Hindi - Stereo"),
        ("en", "HI", nil, "English - SDH"),
        ("en", "English.Forced.SRT", nil, "English - Forced"), ("zh", "简", nil, "Chinese - 简"),
        ("en", "ENG (aac)", "5.1", "English - 5.1"), ("en", nil, "Dolby 5.1", "English - Dolby 5.1"),
        ("en", "English", "Stereo", "English - Stereo"), ("en", "eng", nil, "English"),
        ("en", "English DTS-HD MA 5.1 @ 1509 kb/s", "DTS 5.1", "English - DTS 5.1"),
        ("en", "E-AC-3 5.1 640kbps", "Dolby 5.1", "English - Dolby 5.1"),
        ("en", "Dolby Digital Plus 5.1 [Original]", "Dolby 5.1", "English - Original - Dolby 5.1"),
        ("en", nil, "Dolby Digital Plus 5.1", "English - Dolby Digital Plus 5.1"),
        ("en", "Atmos", "Dolby Digital Plus 5.1", "English - Dolby Atmos 5.1"),
        ("en", "TrueHD Atmos 7.1", "TrueHD 7.1", "English - Dolby Atmos 7.1"),
        ("en", "DDP5.1 48kHz 24bit", "Dolby 5.1", "English - Dolby 5.1"),
        ("nl", "Nederlands (AAC 2.0)", "Stereo", "Dutch - Stereo"),
        ("es", "Español (Latinoamérica)", "Dolby 5.1", "Spanish - Latinoamérica - Dolby 5.1"),
        ("fr", "Canadian French - AC3", "Dolby 5.1", "French - Canadian - Dolby 5.1"),
        ("en", "www.site.example.com", "5.1", "English - 5.1"),
        ("en", "Home.Alone.1990.1080p-ABC", "5.1", "English - 5.1"),
        (nil, "ENG", "5.1", "English - 5.1"), (nil, "Signs", nil, "Signs"), (nil, " ", "5.1", "Unknown - 5.1"),
        (nil, nil, nil, "Unknown"), ("en", "Director's Cut", "5.1", "English - Director's Cut - 5.1"),
        ("en", "English (Forced)", nil, "English - Forced"), ("en", "English [SDH] (SRT)", nil, "English - SDH"),
        ("en", "Commentary by director Chris Columbus and actor Macaulay Culkin", "Stereo", "Commentary"),
    ] as [(String?, String?, String?, String)])
func trackNamesAreShort(language: String?, title: String?, sound: String?, name: String) {
    #expect(MediaTrack(id: 1, language: Language(language), title: title, sound: sound).label == name)
}

@Test func flagsAreSaidOnce() {
    let track = MediaTrack(
        id: 1, language: Language("en"), title: "English SDH Forced", isForced: true, isHearingImpaired: true)
    #expect(track.label == "English - Forced - SDH")
}

@Test func namesInOneMenuFitAndDiffer() {
    func names(_ titles: String...) -> [String] {
        MediaTrack.named(
            titles.enumerated().map { MediaTrack(id: $0, language: Language("en"), title: $1, sound: "5.1") }
        ).map(\.name)
    }
    #expect(names("ENG", "Commentary with the cast") == ["English - 5.1", "Commentary"])
    #expect(names("Cast Commentary", "ENG", "Comments: crew") == ["Commentary 1", "English - 5.1", "Commentary 2"])
    #expect(names("ENG (aac)", "English") == ["English - 5.1", "English - 5.1 (2)"])
    let long = names(String(repeating: "Very Long Name ", count: 9))[0]
    #expect(long.count <= MediaTrack.longest && long.hasPrefix("English - Very") && long.hasSuffix("… - 5.1"))
}

@Test func twoDTSTracksCanBeToldApart() {
    let tracks = ["DTS-HD MA 5.1", "DTS 5.1", "DTS:X 5.1"].enumerated().map {
        MediaTrack(id: $0, language: Language("en"), title: $1, sound: "DTS 5.1")
    }
    #expect(
        MediaTrack.named(tracks).map(\.name) == ["English - DTS-HD 5.1", "English - DTS 5.1", "English - DTS:X 5.1"])
}

@Test func forcedInTheTitleIsNotPickedAsFull() {
    let tracks = [
        MediaTrack(id: 1, language: Language("en"), title: "English (Forced)"),
        MediaTrack(id: 2, language: Language("en")),
    ]
    #expect(TrackChoice(subtitles: .init(language: Language("en"))).subtitles(in: tracks)?.id == 2)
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

@Test func pictureFactsAreShort() {
    #expect(PictureFormat.size(width: 3840, height: 1600) == "4K")
    #expect(PictureFormat.size(width: 1920, height: 800) == "1080p")
    #expect(PictureFormat.size(width: 720, height: 576) == "576p" && PictureFormat.size(width: 0, height: 0) == nil)
    #expect(PictureFormat.codec("hevc") == "HEVC" && PictureFormat.codec("av1") == "AV1")
    #expect(PictureFormat.frames(24000.0 / 1001) == "23.976 fps" && PictureFormat.frames(25) == "25 fps")
    #expect(PictureFormat.frames(.nan) == nil && PictureFormat.frames(0) == nil)
    #expect(PictureFormat.bytes(13.4 * 1_073_741_824) == "13.4 GB" && PictureFormat.bytes(700 * 1_048_576) == "700 MB")
    #expect(PictureFormat.bytes(0) == nil && PictureFormat.bytes(.infinity) == nil)
    #expect(PictureFormat.speed(size: 13.9e9, length: 7620) == "14.6 Mbps")
    #expect(PictureFormat.speed(size: 1e9, length: 0) == nil && PictureFormat.speed(size: 0, length: 9) == nil)
}

@Test func theMenuSaysWhichSoundIsTheDefault() {
    let first = MediaTrack(id: 0, language: Language("en"), sound: "TrueHD 7.1", isDefault: true)
    let second = MediaTrack(id: 1, language: Language("en"), sound: "Dolby Digital 5.1")
    #expect(
        MediaTrack.named([first, second]).map(\.name) == [
            "English - TrueHD 7.1 (Default)", "English - Dolby Digital 5.1",
        ])
    // With only one there is nothing to tell apart.
    #expect(MediaTrack.named([first]).map(\.name) == ["English - TrueHD 7.1"])
}
