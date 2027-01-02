import Foundation
import Testing

@testable import BijouCore

private func stream(
    _ details: String, _ name: String = "[TB+] Torrentio\n1080p", file: String? = nil, size: Double? = nil,
    family: String? = nil, id: Int = 0
) -> MediaStream {
    MediaStream(
        id: id, name: name, details: details, url: URL(string: "https://a.example/\(abs(details.hashValue))-\(id)")!,
        headers: [:], filename: file, size: size, family: family)
}

private func release(_ details: String, _ name: String = "Torrentio", title: String = "Home Alone") -> Release {
    Release(stream(details, name), title: title)
}

private let length: Double = 103 * 60

private func picker(
    _ speakers: PickSettings.Speakers = .tv, _ quality: PickSettings.Quality = .p2160, language: String = "en",
    size: PickSettings.FileSize = .automatic, speed: Double? = nil, title: String = "Home Alone"
) -> Picker {
    var settings = PickSettings()
    settings.speakers = speakers
    settings.quality = quality
    settings.language = Language(language)!
    settings.fileSize = size
    return Picker(settings: settings, title: title, length: length, speed: speed)
}

private func best(_ picker: Picker, _ names: String...) -> String? {
    picker.ranked([names.enumerated().map { stream($1, id: $0) }]).first?.stream.details
}

// MARK: Reading names

@Test(
    arguments: [
        (
            "Home.Alone.1990.2160p.UHD.BluRay.x265.10bit.HDR.DTS-HD.MA.5.1-RARBG\n👤 9 💾 8.6 GB ⚙️ RARBG", .p2160,
            .surround
        ),
        ("Home Alone 1990 UHD BluRay 2160p DTS-HD MA 5 1 DV HEVC HYBRID REMUX-FraMeSToR", .p2160, .surround),
        ("Home Alone (1990) [HDR ReGrade] 1080p 4K-BDRip [Hin-Eng] DDP 5.1 — PeruGuy", .p1080, .surround),
        ("Game of Thrones S01E02 The Kingsroad REPACK 2160p MAX WEB-DL TrueHD 7 1 Atm", .p2160, .more),
        ("Game.of.Thrones.S01E02.2011.Multi.UHD.BluRay.2160p.x265.HDR.Atmo", .p2160, .more),
        ("Spider-Man Brand New Day 2026 iT WEB-DL 2160p HDR10p DV HEVC DDPA 5.1 x265-E", .p2160, .more),
        ("Home Alone (1990) (2160p HDR BDRip x265 10bit AC3) [4KLiGHT]", .p2160, .unknown),
        ("Movie [2160p] [HDR] [5.1, 7.1, 5.1] [ger, eng, eng]", .p2160, .more),
        ("Home.Alone.1990.720p.WEB.AAC2.0.H264", .p720, .stereo),
        ("Home.Alone.1990.DVDRip.480p.MP3.avi", .low, .stereo),
        ("Home Alone\n👤 2 💾 5.1 GB ⚙️ EXT", .unknown, .unknown),
        ("Home Alone 1990 1080p 7.1 GB", .p1080, .unknown),
        ("Home Alone 1990 4320p Ai Upscale 5.1", .p4320, .surround),
        ("Home.Alone.1990.1080p.DTS-X.mkv", .p1080, .more),
        ("Show.S05.1080p.WEB.h264", .p1080, .unknown), ("Film.1950.2160p.DTS-HD.MA.1.0", .p2160, .stereo),
        ("Film.1950.1080p.TrueHD.2.0", .p1080, .stereo),
        ("", .unknown, .unknown),
    ] as [(String, Release.Resolution, Release.Sound)])
func namesTellPictureAndSound(name: String, resolution: Release.Resolution, sound: Release.Sound) {
    let found = release(name)
    #expect(found.resolution == resolution)
    #expect(found.sound == sound)
}

@Test(
    arguments: [
        ("[TB+] Torrentio\n1080p", true), ("[TB download] Torrentio", false), ("[RD] Something", false),
        ("[TB⚡] Comet 1080p", true), ("[TB⬇️] Comet 1080p", false), ("Fusion ⏳ uncached", false),
        ("Fusion ⚡️ cached", true), ("Torrentio\n4k HDR10+", nil), ("[DV] Server", nil), ("", nil),
    ] as [(String, Bool?)])
func namesTellWhatIsReady(name: String, isReady: Bool?) { #expect(release("x", name).isReady == isReady) }

@Test(arguments: [
    ("Film.2026.1080p.HDCAM.x264", "Film", true), ("Film 2026 1080p TS x264", "Film", true),
    ("Film.2026.HDTS.mkv", "Film", true), ("Film 2026 TELESYNC", "Film", true), ("Film.CAM.avi", "Film", true),
    ("Cam.2018.1080p.NF.WEB-DL.DDP5.1", "Cam", false), ("Cam.2018.CAM.x264", "Cam", true),
    ("Film.2026.1080p.DTS.ts", "Film", false), ("Film.2026.1080p.BluRay.DTS", "Film", false),
])
func cinemaRecordingsAreRecognized(name: String, title: String, isOne: Bool) {
    #expect(release(name, title: title).isCinemaRecording == isOne)
}

@Test func threeDAndSamplesAreRecognized() {
    #expect(release("Avatar.3D.1080p.BluRay.Half-SBS", title: "Avatar").is3D)
    #expect(release("Film.2012.1080p.HSBS").is3D)
    #expect(!release("Step.Up.3D.2010.1080p", title: "Step Up 3D").is3D)
    #expect(release("home.alone.1990.1080p-sample.mkv").isSample)
    #expect(!release("The.Sample.2020.1080p", title: "The Sample").isSample)
}

@Test func sizesAreRead() {
    let gigabyte = 1_073_741_824.0
    #expect(release("x\n👤 5 💾 45.56 GB ⚙️ A").size == 45.56 * gigabyte)
    #expect(release("x 1,5 GB").size == 1.5 * gigabyte)
    #expect(release("x 700 MiB").size == 734_003_200.0)
    #expect(release("x 30 GB pack 💾 2 GB").size == 2 * gigabyte)
    #expect(release("x").size == nil && release("x 0 GB").size == nil)
    #expect(Release(stream("x 5 GB", size: 10), title: "").size == 10)
}

@Test(arguments: [
    ("Film.1990.ITA.ENG.AC3.5.1.sub.ita", ["it", "en"]),
    ("Film [1990] Original (Eng) + Sub (Rus Ukr Eng)", ["en"]),
    ("Film 1990 ENG Subs 1080p", []), ("Film 1990 Dual Lat", ["es"]),
    ("Один дома / Film (1990) BDRemux", ["ru"]), ("Film 1990 Portugues Dublagem", ["pt"]),
])
func languagesAreRead(name: String, codes: [String]) {
    #expect(release(name, title: "Film").languages.map(\.code) == codes)
}

@Test func theTitleIsNotALanguage() {
    #expect(release("The.Italian.Job.1969.1080p", title: "The Italian Job").languages.isEmpty)
    #expect(release("The.Italian.Job.1969.ITALIAN.1080p", title: "The Italian Job").languages.map(\.code) == ["it"])
}

@Test func theNameOfAnEpisodeSaysNothing() {
    let name = "Seinfeld.S02E11.The.Chinese.Restaurant.1080p.BluRay.x264-GRP"
    #expect(Release(stream(name), title: "Seinfeld", episode: "The Chinese Restaurant").languages.isEmpty)
    #expect(release(name, title: "Seinfeld").languages.map(\.code) == ["zh"])
}

@Test func webDLIsNotManyLanguages() {
    #expect(!release("Film.2024.ITALIAN.1080p.WEB-DL").hasManyLanguages)
    #expect(release("Film.2024.German.DL.1080p.BluRay").hasManyLanguages)
    #expect(release("Film.2024.1080p.WEB-DL").group == nil && release("Film.2024.1080p.WEB-NTb").group == "ntb")
    #expect(picker().ranked([[stream("Film.2024.ITALIAN.1080p.WEB-DL")]]).isEmpty)
}

// MARK: Picking

@Test func someVersionsNeverStartByThemselves() {
    let bad = [
        stream("Home.Alone.1990.1080p", "[TB download] Torrentio"), stream("Home.Alone.1990.1080p.HDCAM"),
        stream("Home.Alone.1990.3D.1080p"), stream("home.alone.1990.sample.1080p"),
        stream("Home.Alone.1990.ITALIAN.1080p"), stream("Home Alone 1990 1080p\n👤 3 💾 2 GB\n🇮🇹"),
    ]
    #expect(picker().ranked([bad]).isEmpty)
    #expect(picker().ranked([bad, [stream("Home.Alone.1990.480p")]]).count == 1)
    #expect(picker().ranked([]).isEmpty)
}

@Test func theTVWantsResolutionAndTheReceiverWantsSound() {
    let sharp = "Home.Alone.1990.2160p.AAC2.0", full = "Home.Alone.1990.1080p.DDP5.1"
    let most = "Home.Alone.1990.720p.TrueHD.Atmos.7.1"
    #expect(best(picker(.tv), full, sharp, most) == sharp)
    #expect(best(picker(.two), full, sharp, most) == sharp)
    #expect(best(picker(.surround), sharp, most, full) == full)
    #expect(best(picker(.atmos), sharp, full, most) == most)
    #expect(best(picker(.atmos), sharp, full) == full)
}

@Test func sevenSpeakersAreNotGoodForFive() {
    let five = "Home.Alone.1990.720p.DDP5.1", stereo = "Home.Alone.1990.2160p.AAC2.0"
    let sevens = [
        "Home.Alone.1990.2160p.TrueHD.7.1.Atmos", "Home.Alone.1990.2160p.DDP7.1", "Home Alone 1990 2160p DTS-HD MA 7 1",
        "Home.Alone.1990.2160p.TrueHD.Atmos", "Home.Alone.1990.2160p.DTS-X", "Home Alone 2160p [5.1, 7.1, 5.1]",
    ]
    for seven in sevens {
        #expect(best(picker(.surround), seven, five) == five)
        #expect(best(picker(.surround), stereo, seven) == seven)
        #expect(best(picker(.atmos), five, seven) == seven)
        #expect(picker(.surround).ranked([[stream(seven)]]).first?.note == "No 5.1 version")
    }
    // Atmos on 5.1 is normal 5.1 with something extra.
    let atmos = "Home.Alone.1990.2160p.WEB-DL.DDP5.1.Atmos"
    #expect(best(picker(.surround), five, atmos) == atmos)
    #expect(best(picker(.surround), five, "Home.Alone.1990.2160p.TrueHD.Atmos.5.1") != five)
}

@Test func trueHDInStereoIsNotSeven() {
    let old = "Home.Alone.1990.1080p.TrueHD.2.0"
    #expect(best(picker(.surround), old, "Home.Alone.1990.2160p.AAC2.0") == "Home.Alone.1990.2160p.AAC2.0")
    #expect(!Release(stream(old), title: "Home Alone").isSeven)
    #expect(!Release(stream("Home.Alone.1990.1080p.TrueHD.1.0"), title: "Home Alone").isSeven)
}

@Test func aSevenFromBeforeIsNotPickedAgain() {
    var memory = ReleaseMemory()
    memory.remember(stream("Show.S01E01.2160p.TrueHD.7.1-ABC", family: "one"), for: episode(1))
    var picker = picker(.surround, title: "Show")
    let five = stream("Show.S01E01.1080p.DDP5.1-XYZ", id: 2)
    for number in [1, 2] {
        picker.before = memory.before(episode(number))
        #expect(
            picker.ranked([[stream("Show.S01E01.2160p.TrueHD.7.1-ABC", family: "one", id: 1), five]]).first?.stream.id
                == 2)
    }
}

@Test func theAddonsOrderDecidesATie() {
    let names = ["A", "B", "C"].map { "Home.Alone.1990.1080p.DDP5.1-\($0)\($0)" }
    #expect(best(picker(.surround), names[1], names[0], names[2]) == names[1])
    let order = picker().ranked([[stream("x 1080p", id: 1)], [stream("x 1080p", id: 2)]]).map(\.stream.id)
    #expect(order == [1, 2])
}

@Test func theClosestComesWithAFewWords() {
    let stereo = picker(.surround).ranked([[stream("Home.Alone.1990.2160p.AAC2.0")]]).first
    #expect(stereo?.note == "No 5.1 version")
    #expect(picker(.tv, .p1080).ranked([[stream("Home.Alone.2160p")]]).first?.note == "No 1080p version")
    #expect(best(picker(.tv, .p1080), "Home.Alone.2160p", "Home.Alone.720p") == "Home.Alone.720p")
    #expect(picker(.surround).ranked([[stream("Home.Alone.1990.1080p.DTS")]]).first?.note == nil)
}

@Test func aVersionMayNeedSixtyPercentOfTheSpeed() {
    // 10 GB in 103 minutes is about 13.9 Mbit/s, so it needs 23.2.
    let big = "Home.Alone.2160p 10 GB", small = "Home.Alone.1080p 2 GB", unknown = "Home.Alone.2160p"
    #expect(best(picker(speed: 24e6), small, big) == big)
    #expect(best(picker(speed: 22e6), small, big) == small)
    #expect(best(picker(speed: 24e6), unknown, small) == small)
    #expect(best(picker(speed: 22e6), big, unknown) == unknown)
    #expect(best(picker(), unknown, small) == unknown)
    let slow = picker(speed: 1e6).ranked([[stream(big), stream(small)]])
    #expect(slow.first?.stream.details == small && slow.first?.note == "May stop to load")
}

@Test func fileSizeIsAChoice() {
    let big = "Home.Alone.2160p 60 GB", middle = "Home.Alone.2160p 15 GB", small = "Home.Alone.1080p 4 GB"
    #expect(best(picker(), middle, big, small) == middle)
    #expect(best(picker(size: .best), middle, big, small) == big)
    #expect(best(picker(size: .smaller), big, middle, small) == middle)
    #expect(best(picker(size: .smaller), big, small) == small)
}

@Test func theRightLanguageComesFirst() {
    let clean = "Home.Alone.1990.1080p", first = "Home.Alone.1990.ITA.ENG.2160p", dutch = "Home.Alone.1990.DUTCH.720p"
    #expect(best(picker(), first, clean) == clean)
    #expect(best(picker(), first) == first)
    #expect(best(picker(language: "nl"), clean, dutch) == dutch)
    #expect(best(picker(language: "nl"), clean) == clean)
    #expect(best(picker(language: "it"), clean, first) == first)
}

@Test func strangeHintsAreIgnored() throws {
    let json =
        #"{"streams":[{"url":"https://a.example/v","behaviorHints":{"videoSize":1e25,"bingeGroup":"","filename":" "}}]}"#
    let stream = try #require(try StreamList(json: Data(json.utf8)).streams.first)
    #expect(stream.size == nil && stream.family == nil && stream.filename == nil)
    #expect(picker().ranked([[release8K]]).first?.note == "No 4K version")
}

private let release8K = stream("Home.Alone.4320p")

// MARK: The same as before

private func episode(_ number: Int) -> Playable {
    let json =
        #"{"meta":{"id":"tt1","type":"series","name":"Show","videos":[{"id":"tt1:1:\#(number)","season":1,"episode":\#(number)}]}}"#
    let details = try! TitleDetails(json: Data(json.utf8))
    return Playable(details.seasons[0].episodes[0], of: details.title)
}

@Test func resumingUsesTheSameVersion() throws {
    var memory = ReleaseMemory()
    memory.remember(stream("Show.S01E01.720p.HDCAM\n👤 5 💾 1 GB", id: 7), for: episode(1))
    memory = try ReleaseMemory(json: memory.json())
    var picker = picker(title: "Show")
    picker.before = memory.before(episode(1))
    let lists = [[stream("Show.S01E01.2160p", id: 1), stream("Show.S01E01.720p.HDCAM\n👤 9 💾 1 GB", id: 2)]]
    #expect(picker.ranked(lists).map(\.stream.id) == [2, 1])
}

@Test func theNextEpisodeUsesTheSameRelease() throws {
    var memory = ReleaseMemory()
    memory.remember(stream("Show.S01E01.720p.WEB-ABC", family: "one"), for: episode(1))
    var picker = picker(speed: 10e6, title: "Show")
    picker.before = memory.before(episode(2))
    let other = stream("Show.S01E02.2160p.WEB-XYZ\n💾 1 GB", id: 1)
    let family = stream("Show.S01E02.720p.WEB\n💾 1 GB", family: "one", id: 2)
    let maker = stream("Show.S01E02.720p.WEB-ABC\n💾 1 GB", id: 3)
    let heavy = stream("Show.S01E02.720p.WEB\n💾 90 GB", family: "one", id: 4)
    #expect(picker.ranked([[heavy, other, maker, family]]).map(\.stream.id) == [2, 3, 1, 4])
}

@Test func theSameReleaseInAnotherLanguageIsNotPicked() {
    var memory = ReleaseMemory()
    memory.remember(stream("Show.S01E01.1080p.WEB-ABC", family: "one"), for: episode(1))
    var picker = picker(title: "Show")
    picker.before = memory.before(episode(2))
    let dubbed = stream("Show.S01E02.ITALIAN.1080p.WEB-ABC", family: "one", id: 1)
    #expect(picker.ranked([[dubbed, stream("Show.S01E02.720p.WEB", id: 2)]]).map(\.stream.id) == [2])
}

@Test func theMemoryHoldsNoNamesOrLinks() throws {
    var memory = ReleaseMemory()
    memory.remember(stream("Secret.Name.1080p-GRP", file: "Secret.Name.mkv", family: "fam|SECRET"), for: episode(1))
    let text = String(decoding: try memory.json(), as: UTF8.self)
    for word in ["Secret", "SECRET", "GRP", "grp", "example"] { #expect(!text.contains(word)) }
    #expect(throws: (any Error).self) { try ReleaseMemory(json: Data("x".utf8)) }
}

// MARK: Another language

@Test(
    arguments: [
        "Film.1990.PL.1080p.BluRay.DD5.1", "Film.1990.PLDUB.1080p", "Film 1990 1080p Lektor PL",
        "Film.1990.1080p.DUB.PL",
    ])
func polishNamesAreRead(name: String) {
    #expect(release(name, title: "Film").languages.map(\.code) == ["pl"])
    #expect(best(picker(title: "Film"), name) == nil)
}

@Test func polishSubtitlesAreFine() {
    for name in ["Film.1990.1080p.PL.SUBS", "Film.1990.1080p.Napisy.PL", "Film.1990.1080p.SUB.PL"] {
        #expect(best(picker(title: "Film"), name) == name)
    }
}

private func sound(_ language: String?, _ title: String? = nil) -> MediaTrack {
    MediaTrack(id: 0, language: Language(language), title: title, sound: "Dolby 5.1")
}

@Test func theTracksTellTheLanguage() {
    let english = picker()
    #expect(english.otherLanguage(in: [sound("pol")])?.code == "pl")
    #expect(english.otherLanguage(in: [sound("pol"), sound("eng")]) == nil)
    #expect(english.otherLanguage(in: [sound("pol"), sound("eng", "Commentary")])?.code == "pl")
    // A Korean series with a French dub in front.
    let korean = Language("ko")!
    #expect(english.otherLanguage(in: [sound("fre"), sound("kor")], accepting: [korean]) == korean)
    #expect(english.otherLanguage(in: [sound("fre")], accepting: [korean])?.code == "fr")
    // Not sure is not wrong.
    #expect(english.otherLanguage(in: []) == nil)
    for code in [nil, "und", "qaa"] { #expect(english.otherLanguage(in: [sound("pol"), sound(code)]) == nil) }
    // The original is fine for who chose another language.
    #expect(picker(language: "nl").otherLanguage(in: [sound("eng")]) == nil)
    #expect(picker(language: "nl").otherLanguage(in: [sound("pol")])?.code == "pl")
}

@Test func theUsersLanguageStarts() {
    #expect(picker().spoken(chosen: nil).map(\.code) == ["en"])
    #expect(picker(language: "nl").spoken(chosen: nil).map(\.code) == ["nl", "en"])
    #expect(picker().spoken(chosen: Language("ko")).map(\.code) == ["ko", "en"])
}

@Test func aSeriesInAnotherLanguageIsRemembered() throws {
    var memory = ReleaseMemory()
    memory.remember(stream("Show.S01E01.1080p"), for: episode(1), in: Language("ko"))
    memory = try ReleaseMemory(json: memory.json())
    #expect(memory.language(episode(2))?.code == "ko")
    memory.remember(stream("Show.S01E02.1080p"), for: episode(2))
    #expect(memory.language(episode(3)) == nil)
    // What older versions of Bijou saved has no language.
    let old = String(decoding: try memory.json(), as: UTF8.self).replacing(#"language":"#, with: #"other":"#)
    #expect(try ReleaseMemory(json: Data(old.utf8)).before(episode(1)) == memory.before(episode(1)))
}

// MARK: Trying and speed

@Test func itStopsAfterThreeTries() {
    let picks = (0..<5).map { Pick(stream: stream("x", id: $0), note: nil) }
    var tries = Tries()
    #expect((0..<4).map { _ in tries.next(picks)?.stream.id } == [0, 1, 2, nil])
    var short = Tries()
    #expect(short.next([picks[0]]) != nil && short.next([picks[0]]) == nil)
}

@Test func waitingClipsAreShort() {
    #expect(Tries.isWaitingClip(30, length: length))
    #expect(!Tries.isWaitingClip(95 * 60, length: length))
    #expect(!Tries.isWaitingClip(700, length: length))
    #expect(Tries.isWaitingClip(30, length: nil) && !Tries.isWaitingClip(1300, length: nil))
    #expect(!Tries.isWaitingClip(0, length: length) && !Tries.isWaitingClip(.nan, length: nil))
}

@Test func settingsSurviveBrokenParts() throws {
    let json = #"{"quality":"p1080","speakers":"cinema","language":"xx-","fileSize":5}"#
    let settings = try JSONDecoder().decode(PickSettings.self, from: Data(json.utf8))
    #expect(settings.quality == .p1080 && settings.speakers == .tv && settings.fileSize == .automatic)
    #expect(try JSONDecoder().decode(PickSettings.self, from: JSONEncoder().encode(settings)) == settings)
}

@Test(arguments: [("103 min", 6180), ("1h 43min", 6180), ("1 h", 3600), ("57", 3420), ("unknown", nil), ("", nil)])
func runningTimesAreRead(text: String, seconds: Double?) { #expect(TitleDetails.seconds(text) == seconds) }

// MARK: Speed

@Test func aSmallerVersionIsClearlySmaller() {
    let now = stream("Home.Alone.2160p 20 GB", id: 1), close = stream("Home.Alone.2160p 18 GB", id: 2)
    let small = stream("Home.Alone.1080p 5 GB", id: 3)
    #expect(picker().smaller(than: now, in: [[now, close, small]])?.stream.id == 3)
    #expect(picker().smaller(than: now, in: [[now, close]]) == nil)
    #expect(picker().smaller(than: stream("x 1080p"), in: [[stream("x 720p", id: 4)]])?.stream.id == 4)
}

@Test func speedIsTheBestStretch() {
    var meter = SpeedMeter(span: 2)
    for (time, bytes) in [(0, 0), (1, 1_000_000), (2, 3_000_000), (3, 5_000_000), (9, 5_000_000)] {
        meter.add(bytes: Int64(bytes), at: Double(time))
    }
    #expect(meter.speed == 16_000_000)
    meter.add(bytes: 10, at: 10)  // a new count
    #expect(meter.speed == 16_000_000)
    #expect(SpeedMeter(span: 1).speed == nil)
}

@Test func onlyWaitingLowersTheSavedSpeed() {
    #expect(SpeedMeter.toSave(old: 50, measured: 20, hadToWait: false) == 50)
    #expect(SpeedMeter.toSave(old: 50, measured: 20, hadToWait: true) == 20)
    #expect(SpeedMeter.toSave(old: 50, measured: 80, hadToWait: false) == 80)
    #expect(SpeedMeter.toSave(old: nil, measured: 20, hadToWait: false) == 20)
    #expect(SpeedMeter.toSave(old: 50, measured: nil, hadToWait: true) == 50)
}

@Test func threeWaitsInFiveMinutesAreTooMany() {
    var counter = WaitCounter()
    counter.jump(at: 0)
    let early = counter.wait(at: 3)
    #expect(!early)
    #expect(!counter.hadToWait)
    #expect([5, 100, 200, 300].map { counter.wait(at: $0) } == [false, false, false, true])
    #expect([1000, 1200, 1400, 1450].map { counter.wait(at: $0) } == [false, false, false, true])
    #expect(counter.hadToWait)
}

@Test(arguments: [
    ("Home.Alone.1990.2160p.DDP5.1.mkv\n💾 14 GB", "4K · Dolby 5.1 · 14 GB"),
    ("Home.Alone.1990.2160p.TrueHD.7.1.Atmos\n💾 61.24 GB", "4K · Dolby Atmos 7.1 · 61 GB"),
    ("Home.Alone.1990.1080p.DTS-HD.MA.5.1\n💾 8.52 GB", "1080p · DTS 5.1 · 8.5 GB"),
    ("Home Alone 720p AAC2.0\n💾 700 MB", "720p · Stereo · 700 MB"), ("Home.Alone.1990.1080p.DTS", "1080p · DTS"),
    ("Home.Alone", "Unknown version"), ("", "Unknown version"), ("Home Alone 💾 0 GB", "Unknown version"),
    ("Home Alone 1080p 💾 2 GB", "1080p · 2 GB"),
])
func versionsHaveShortNames(details: String, label: String) {
    #expect(Release(stream(details, "[TB+] Torrentio"), title: "Home Alone").label == label)
}

@Test func theUsersLanguageIsNamedFirst() {
    func about(_ details: String, _ wanted: String = "en") -> String? {
        Release(stream(details), title: "Film").about(for: Language(wanted)!)
    }
    #expect(about("Film.1080p\n🇧🇬 / 🇬🇧") == "English, Bulgarian")
    #expect(about("Film.2023.Ger.Fre.Eng.Ita.Esp.1080p") == "English and 4 more")
    #expect(about("Film.2023.Ger.Fre.Eng.Ita.Dutch.1080p", "nl") == "Dutch, English and 3 more")
    #expect(about("Film.2023.Ger.Fre.Ita.Esp.1080p") == "German and 3 more")
}

// As Torrentio really sends them.
@Test func flagsOfSubtitlesAreNotTheSound() {
    let many = "Film 2023 1080p WEBRip 6CH x265 HEVC-PSA\n👤 55 💾 2.95 GB ⚙️ Site\n🇬🇧 / 🇯🇵 / 🇮🇹 / 🇵🇹 / 🇪🇸 / 🇰🇷 / 🇨🇳 / 🇧🇬 / 🇭🇷"
    let nordic = "Film 2023 NORDIC DTS 1080p BluRay\n👤 13 💾 9.94 GB ⚙️ Site\nMulti Subs / 🇩🇰 / 🇫🇮 / 🇸🇪 / 🇳🇴"
    for details in [many, nordic] {
        let release = Release(stream(details), title: "Film")
        #expect(release.flags.isEmpty && release.about(for: .english) == nil)
        #expect(best(picker(title: "Film"), details) == details)
    }
    // Only a few, so these are the sound.
    #expect(release("Film 2023 1080p\n🇵🇱", title: "Film").flags.map(\.code) == ["pl"])
}

@Test func whatToKnowBeforeChoosing() {
    func about(_ details: String, _ name: String = "[TB+] T") -> String? {
        Release(stream(details, name), title: "Home Alone").about(for: .english)
    }
    #expect(about("Home.Alone.1990.1080p") == nil)
    #expect(about("Home.Alone.1990.HDCAM", "[TB download] T") == "Not ready yet · Cinema recording")
    #expect(about("Home.Alone.1990.ITALIAN.1080p") == "Italian")
}

@Test func aPickSaysWhy() {
    let five = stream("Home.Alone.1990.2160p.DDP5.1\n💾 10 GB")
    #expect(picker(.surround).ranked([[five]]).first?.why == "Fits your TV and speakers")
    #expect(picker(.surround).ranked([[stream("Home.Alone.1990.2160p.AAC2.0")]]).first?.why == "No 5.1 version")
}

@Test func theShortListHasDifferentVersions() {
    let names = [
        "2160p.DDP5.1\n💾 9 GB", "1080p.DDP5.1\n💾 4 GB", "1080p.DDP5.1\n💾 4 GB", "1080p.DDP5.1\n💾 2 GB", "HDCAM",
    ]
    let streams = names.enumerated().map { stream("Home.Alone.1990.\($1)", id: $0) }
    let picker = picker(.surround, .p1080)
    let picks = picker.ranked([streams])
    #expect(picker.highlights(of: picks).map(\.stream.id) == [1, 3, 0])
    #expect(picker.highlights(of: picks, count: 2).map(\.stream.id) == [1, 3])
    #expect(picker.highlights(of: []).isEmpty)
    // The same link, and another add-on says more about it.
    let again = MediaStream(
        id: 0, name: "Other", details: "Home.Alone.1990.1080p", url: streams[1].url, headers: [:], filename: nil)
    #expect(picker.highlights(of: picker.ranked([streams, [again]])).count == 3)
}

@Test func theFullListStartsWithWhatFits() {
    let names = ["HDCAM", "2160p.DDP5.1", "1080p.DDP5.1", "ITALIAN.1080p"]
    let streams = names.enumerated().map { stream("Home.Alone.1990.\($1)", id: $0) }
    let picks = picker(.surround, .p1080).ranked([streams])
    #expect(Picker.arranged(streams, by: picks).map(\.id) == [2, 1, 0, 3])
    #expect(Picker.arranged(streams, by: []).map(\.id) == [0, 1, 2, 3])
    // Two add-ons can have the same link.
    #expect(Picker.arranged(streams + streams, by: picks + picks).count == 8)
}
