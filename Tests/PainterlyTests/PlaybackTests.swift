import Testing
@testable import Painterly

private func playing(screens: Int = 1) -> Playback {
    var playback = Playback(startingAt: 0)
    playback.update(at: 0) { $0.coveredScreens = Array(repeating: false, count: screens) }
    return playback
}

@Test(arguments: [
    \Playback.isPaused, \.reduceMotion, \.isScreenAsleep, \.isScreenLocked, \.coveredScreens[0],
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

@Test func reduceMotionAtLaunchKeepsAllScreensStillAndAllowsSceneEdits() {
    var playback = Playback(startingAt: 0)
    playback.update(at: 0) { $0.reduceMotion = true }
    playback.update(at: 1) { $0.coveredScreens = [false, false] }
    #expect(playback.canCheckForEdits)
    #expect(playback.frameRate(onScreen: 0) == nil)
    #expect(playback.frameRate(onScreen: 1) == nil)
    #expect(playback.seconds(at: 10) == 0)
}

@Test func manualPauseAndReduceMotionCanEndInEitherOrder() {
    var playback = playing()
    playback.update(at: 1) { $0.isPaused = true }
    playback.update(at: 2) { $0.reduceMotion = true }
    playback.update(at: 3) { $0.reduceMotion = false }
    #expect(playback.isPaused)
    #expect(!playback.canPlay)

    playback.update(at: 4) { $0.reduceMotion = true }
    playback.update(at: 5) { $0.isPaused = false }
    #expect(!playback.canPlay)
    playback.update(at: 6) { $0.reduceMotion = false }
    #expect(playback.seconds(at: 7) == 2)
}

@Test func rateChosenWhileStillAppliesAfterReduceMotionAndLowPowerModeEnd() {
    var playback = playing()
    playback.update(at: 1) { $0.reduceMotion = true }
    playback.update(at: 2) { $0.frameRate = .high }
    playback.update(at: 3) { $0.isLowPowerMode = true }
    #expect(playback.frameRate(onScreen: 0) == nil)
    playback.update(at: 4) { $0.reduceMotion = false }
    #expect(playback.frameRate(onScreen: 0) == .low)
    playback.update(at: 5) { $0.isLowPowerMode = false }
    #expect(playback.frameRate(onScreen: 0) == .high)
}

@Test func statusTracksCoverageAcrossDisplays() {
    var playback = playing(screens: 3)
    #expect(playback.status == "Playing")
    playback.update(at: 1) { $0.coveredScreens = [true, false, true] }
    #expect(playback.status == "2/3 covered")
    playback.update(at: 2) { $0.isLowPowerMode = true }
    #expect(playback.status == "2/3 covered · 15 fps")
    playback.update(at: 3) { $0.coveredScreens = [true, true, true] }
    #expect(playback.status == "Paused · Covered")
    playback.update(at: 4) { $0.isPaused = true }
    #expect(playback.status == "Paused manually")
}

@Test func statusOnlyShowsLowPowerModeWhenItReducesTheRate() {
    var playback = playing()
    playback.update(at: 1) { $0.isLowPowerMode = true }
    #expect(playback.status == "15 fps · Low Power")
    playback.update(at: 2) { $0.frameRate = .low }
    #expect(playback.status == "Playing")
}

@Test func statusIgnoresCoverageWhileChecksAreSuspended() {
    var playback = playing()
    playback.update(at: 1) { $0.coveredScreens = [true] }
    playback.update(at: 2) { $0.isScreenLocked = true }
    #expect(playback.status == "Paused")
    playback.update(at: 3) {
        $0.isScreenLocked = false
        $0.isScreenAsleep = true
    }
    #expect(playback.status == "Paused")
}

@Test func noDisplaysShowPaused() {
    var playback = playing(screens: 0)
    playback.update(at: 1) { $0.isLowPowerMode = true }
    #expect(playback.status == "Paused")
}

@Test func statusExplainsWhyResumingCanLeaveTheSceneStill() {
    var playback = playing()
    playback.update(at: 1) {
        $0.isPaused = true
        $0.reduceMotion = true
        $0.isLowPowerMode = true
    }
    #expect(playback.status == "Paused manually")
    playback.update(at: 2) { $0.isPaused = false }
    #expect(playback.status == "Paused · Reduce Motion")
    playback.update(at: 3) { $0.reduceMotion = false }
    #expect(playback.status == "15 fps · Low Power")
}
