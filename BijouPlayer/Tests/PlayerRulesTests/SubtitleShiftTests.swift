import PlayerRules
import Testing

@Test func subtitlesMoveInHalfSeconds() {
    var shift = SubtitleShift.none
    #expect(shift.name == nil)
    shift = shift.later
    #expect(shift.name == "0.5 s later")
    shift = shift.later.later
    #expect(shift.seconds == 1.5)
    shift = shift.earlier.earlier.earlier
    #expect(shift == .none)
    #expect(shift.earlier.earlier.name == "1 s earlier")
}

@Test func subtitlesDoNotMoveTooFar() {
    var (late, early) = (SubtitleShift.none, SubtitleShift.none)
    for _ in 0..<500 { (late, early) = (late.later, early.earlier) }
    #expect(late.seconds == 30)
    #expect(early.seconds == -30)
}
