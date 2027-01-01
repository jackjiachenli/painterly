import Testing
@testable import Painterly

private func playing(screens: Int = 1) -> Playback {
    var playback = Playback(startingAt: 0)
    playback.update(at: 0) { $0.coveredScreens = Array(repeating: false, count: screens) }
    return playback
}

@Test(arguments: [
    \Playback.isPaused, \.isScreenAsleep, \.isScreenLocked, \.coveredScreens[0],
] as [WritableKeyPath<Playback, Bool> & Sendable])
func eachReasonToStopFreezesTheDrawingAndTheClock(reason: WritableKeyPath<Playback, Bool> & Sendable) {
    var playback = playing()
    #expect(playback.isPlaying(onScreen: 0))

    playback.update(at: 10) { $0[keyPath: reason] = true }
    #expect(!playback.isPlaying(onScreen: 0))
    #expect(playback.seconds(at: 60) == 10)

    playback.update(at: 60) { $0[keyPath: reason] = false }
    #expect(playback.isPlaying(onScreen: 0))
    #expect(playback.seconds(at: 65) == 15)
}

@Test func wakingWhileLockedStaysStopped() {
    var playback = playing()
    playback.update(at: 1) { $0.isScreenLocked = true }
    playback.update(at: 2) { $0.isScreenAsleep = true }
    playback.update(at: 3) { $0.isScreenAsleep = false }
    #expect(!playback.isPlaying(onScreen: 0))
}

@Test func clockRunsWhileAnyScreenIsShowing() {
    var playback = playing(screens: 2)
    playback.update(at: 10) { $0.coveredScreens = [true, false] }
    #expect(!playback.isPlaying(onScreen: 0))
    #expect(playback.isPlaying(onScreen: 1))
    #expect(playback.seconds(at: 20) == 20)
}

@Test func lowPowerModeSlowsEveryFrameRateUntilItEnds() {
    var playback = playing()
    for rate in FrameRate.allCases {
        playback.update(at: 1) { $0.frameRate = rate }
        #expect(playback.frameRate(onScreen: 0) == rate)
        playback.update(at: 2) { $0.isLowPowerMode = true }
        #expect(playback.frameRate(onScreen: 0) == .low)
        playback.update(at: 3) { $0.isLowPowerMode = false }
        #expect(playback.frameRate(onScreen: 0) == rate)
    }
}

@Test func aStoppedScreenDrawsNoFrames() {
    var playback = playing()
    playback.update(at: 1) { $0.isPaused = true }
    #expect(playback.frameRate(onScreen: 0) == nil)
}
