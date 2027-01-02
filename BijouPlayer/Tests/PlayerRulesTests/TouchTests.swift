import Foundation
import Testing

@testable import PlayerRules

/// A finger that goes around the ring. Zero degrees is at the top, and clockwise is above zero.
private func around(
    from start: Double, to end: Double, radius: Double = 0.9, tracker: inout TouchTracker, time: inout Double
) -> (turned: Double, other: [TouchTracker.Event]) {
    var turned = 0.0
    var other: [TouchTracker.Event] = []
    let steps = Int(abs(end - start) / 6)
    for index in 0...steps {
        let angle = (start + (end - start) * Double(index) / Double(steps)) * .pi / 180
        time += 0.016
        switch tracker.move(x: radius * sin(angle), y: radius * cos(angle), at: time) {
        case .turned(let part): turned += part
        case .nothing: break
        case let event: other.append(event)
        }
    }
    return (turned, other)
}

@Test(arguments: [(0.0, 720.0), (720, 0), (170, 530), (-90, 270)])
func aTurnAroundTheRingIsTwoMinutes(start: Double, end: Double) {
    var tracker = TouchTracker()
    var time = 0.0
    let (turned, other) = around(from: start, to: end, tracker: &tracker, time: &time)
    #expect(other.isEmpty && tracker.isTurning(at: time) && tracker.mayTurn)
    var scrub = Scrub(from: 3600, duration: 7200)!
    scrub.turn(by: turned)
    let wanted = (end - start) / 360 * 120
    // A little goes into being sure that it is a turn.
    #expect(abs(scrub.target - 3600 - wanted) < 8)
    #expect((scrub.target > 3600) == (end > start))
}

@Test func theMiddleIsNotTheRing() {
    var tracker = TouchTracker()
    var time = 0.0
    let (turned, other) = around(from: 0, to: 360, radius: 0.3, tracker: &tracker, time: &time)
    #expect(turned == 0 && !tracker.mayTurn)
    #expect(!other.contains { if case .turned = $0 { true } else { false } })
}

@Test func aTurnThroughTheMiddleDoesNotJump() {
    var tracker = TouchTracker()
    var time = 0.0
    _ = around(from: 0, to: 90, tracker: &tracker, time: &time)
    #expect(tracker.move(x: 0.1, y: 0.1, at: time + 0.02) == .turned(0))
    // On the other side: a new beginning, and not half a turn.
    #expect(tracker.move(x: -0.9, y: 0, at: time + 0.04) == .turned(0))
    #expect(tracker.move(x: 0, y: 0, at: time + 0.06) == .lifted(speed: 0))
    #expect(!tracker.isTouched)
}

@Test(arguments: [(-0.9, 0.0), (-0.9, 0.2), (-0.3, 0.0), (0.0, 0.1)])
func aSwipeIsNotATurn(start: Double, height: Double) {
    var tracker = TouchTracker()
    var time = 0.0
    var swiped = 0.0
    for x in stride(from: start, through: 0.95, by: 0.05) {
        time += 0.01
        switch tracker.move(x: x, y: height, at: time) {
        case .swiped(let part, _): swiped += part
        case .nothing: break
        case let event: Issue.record("\(event)")
        }
    }
    #expect(swiped > 0.2)
    guard case .lifted(let speed) = tracker.move(x: 0, y: 0, at: time + 0.01) else {
        Issue.record("not lifted")
        return
    }
    #expect(speed > 1)
}

@Test func aFingerThatRestsDoesNotGlide() {
    var tracker = TouchTracker()
    for step in 0...10 { _ = tracker.move(x: -0.5 + Double(step) * 0.1 + 0.01, y: 0.01, at: Double(step) * 0.01) }
    #expect(tracker.move(x: 0, y: 0, at: 1) == .lifted(speed: 0))
}

@Test func upAndDownIsForTheButtons() {
    var tracker = TouchTracker()
    var events: [TouchTracker.Event] = []
    for step in 0...10 { events.append(tracker.move(x: 0.01, y: 0.3 - Double(step) * 0.06, at: Double(step) * 0.01)) }
    #expect(events.filter { $0 != .nothing } == [.movedAway])
}

@Test func aRestingOrBrokenFingerDoesNothing() {
    var tracker = TouchTracker()
    #expect(tracker.move(x: 0, y: 0, at: 0) == .nothing)
    for time in 0..<50 { #expect(tracker.move(x: 0.9, y: 0.01 * Double(time % 3), at: Double(time)) == .nothing) }
    #expect(tracker.move(x: .nan, y: 1, at: 60) == .nothing && !tracker.mayTurn)
}
