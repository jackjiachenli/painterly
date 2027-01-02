import QuartzCore

enum FrameRate: Int, CaseIterable {
    case low = 15
    case medium = 30
    case high = 60
}

struct Playback {
    var isPaused = false
    var reduceMotion = false
    var isScreenAsleep = false
    var isScreenLocked = false
    var coveredScreens: [Bool] = []
    var frameRate = FrameRate.medium
    var isLowPowerMode = false
    private var clock: AnimationClock

    init(startingAt timestamp: CFTimeInterval) {
        clock = AnimationClock(startingAt: timestamp)
    }

    var canCheckForEdits: Bool { !isPaused && !isScreenAsleep && !isScreenLocked }

    var canPlay: Bool { canCheckForEdits && !reduceMotion }

    func isPlaying(onScreen index: Int) -> Bool { canPlay && !coveredScreens[index] }

    var status: String {
        if isPaused { return "Paused manually" }
        if reduceMotion { return "Paused · Reduce Motion" }
        guard canPlay, !coveredScreens.isEmpty else { return "Paused" }
        let covered = coveredScreens.count(where: { $0 })
        if covered == coveredScreens.count { return "Paused · Covered" }

        var reasons: [String] = []
        if covered > 0 {
            reasons.append("\(covered)/\(coveredScreens.count) covered")
        }
        if effectiveFrameRate != frameRate {
            let rate = "\(effectiveFrameRate.rawValue) fps"
            reasons.append(covered > 0 ? rate : "\(rate) · Low Power")
        }
        return reasons.isEmpty ? "Playing" : reasons.joined(separator: " · ")
    }

    private var effectiveFrameRate: FrameRate { isLowPowerMode ? .low : frameRate }

    func frameRate(onScreen index: Int) -> FrameRate? {
        guard isPlaying(onScreen: index) else { return nil }
        return effectiveFrameRate
    }

    func seconds(at timestamp: CFTimeInterval) -> Double { clock.seconds(at: timestamp) }

    mutating func update(at timestamp: CFTimeInterval, _ change: (inout Playback) -> Void) {
        change(&self)
        if coveredScreens.indices.contains(where: isPlaying) {
            clock.resume(at: timestamp)
        } else {
            clock.pause(at: timestamp)
        }
    }
}
