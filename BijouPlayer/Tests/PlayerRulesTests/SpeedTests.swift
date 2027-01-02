import Testing

@testable import PlayerRules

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
