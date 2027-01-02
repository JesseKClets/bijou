import Foundation
import Testing

@testable import PlayerRules

@Test func scrubbingStaysInsideTheFilm() throws {
    var scrub = try #require(Scrub(from: 100, duration: 600))
    scrub.jump(by: -500)
    #expect(scrub.target == 0 && scrub.progress == 0)
    scrub.jump(by: 9999)
    #expect(scrub.target == 600 && scrub.progress == 1 && scrub.start == 100)
    scrub.jump(by: .nan)
    #expect(scrub.target == 600)
    #expect(Scrub(from: 700, duration: 600)?.target == 600)
    for length in [0, -1, .nan, .infinity] { #expect(Scrub(from: 0, duration: length) == nil) }
    #expect(Scrub(from: .nan, duration: 600) == nil)
}

@Test func aFasterSwipeGoesFurther() throws {
    let start = try #require(Scrub(from: 3600, duration: 7200))
    var (slow, fast) = (start, start)
    slow.swipe(by: 0.5, speed: 0.5)
    fast.swipe(by: 0.5, speed: 6)
    #expect(slow.target > 3600 && fast.target - 3600 > 2 * (slow.target - 3600))
    // A big jump, but never the whole film at once.
    #expect(fast.target - 3600 > 600 && fast.target < 7200)
}

@Test func aGlideSlowsDownAndStops() throws {
    var scrub = try #require(Scrub(from: 600, duration: 7200))
    scrub.release(speed: 0.2)
    #expect(!scrub.isGliding)
    scrub.release(speed: 3)
    var steps: [Double] = []
    while scrub.isGliding, steps.count < 600 {
        let before = scrub.target
        scrub.glide(for: 1.0 / 60)
        steps.append(scrub.target - before)
    }
    #expect(steps.count < 180 && steps == steps.sorted(by: >) && scrub.target < 7200)
    scrub.release(speed: -3)
    // A finger on the pad stops it.
    scrub.turn(by: 0)
    #expect(!scrub.isGliding)
}

@Test func timesAreShort() {
    #expect(clockTime(0) == "0:00" && clockTime(65.9) == "1:05" && clockTime(3723) == "1:02:03")
    #expect(clockTime(65, withHours: true) == "0:01:05")
    #expect(clockTime(-5) == "0:00" && clockTime(.nan) == "0:00" && clockTime(.infinity) == "0:00")
}

@Test func theNearestPictureIsShown() {
    var shelf = PreviewShelf<String>(limit: 100)
    #expect(shelf.nearest(to: 5) == nil)
    for time in [60.0, 0, 120] { shelf.add("\(Int(time))", at: time, bytes: 10) }
    #expect(shelf.nearest(to: 29) == "0" && shelf.nearest(to: 31) == "60" && shelf.nearest(to: 9999) == "120")
    #expect(shelf.nearest(to: .nan) == nil)
    shelf.add("new", at: 60, bytes: 20)
    #expect(shelf.nearest(to: 60) == "new" && shelf.count == 3 && shelf.bytes == 40)
    shelf.clear()
    #expect(shelf.nearest(to: 60) == nil && shelf.bytes == 0)
}

@Test func theShelfNeverGoesOverItsLimit() {
    var shelf = PreviewShelf<Int>(limit: 100)
    for time in 0..<500 {
        shelf.add(time, at: Double(time), bytes: 10)
        #expect(shelf.bytes <= 100)
    }
    // Far away went first.
    #expect(shelf.count == 10 && shelf.nearest(to: 0) == 490)
    shelf.add(-1, at: 0, bytes: 10)
    #expect(shelf.count == 10 && shelf.nearest(to: 0) == -1)
    shelf.add(7, at: 7, bytes: 101)
    #expect(shelf.nearest(to: 7) != 7 && shelf.bytes == 100)
}
