import Testing
@testable import Painterly

@Test func clockCarriesOnFromWhereItPaused() {
    var clock = AnimationClock(startingAt: 100)
    #expect(clock.seconds(at: 105) == 5)

    clock.pause(at: 110)
    #expect(clock.isPaused)
    #expect(clock.seconds(at: 500) == 10)

    clock.resume(at: 1000)
    #expect(!clock.isPaused)
    #expect(clock.seconds(at: 1003) == 13)
}

@Test func repeatedPausesAndResumesChangeNothing() {
    var clock = AnimationClock(startingAt: 0)
    clock.resume(at: 5)
    clock.pause(at: 10)
    clock.pause(at: 20)
    #expect(clock.seconds(at: 30) == 10)
}
