import QuartzCore

struct Playback {
    var isPaused = false
    var isScreenAsleep = false
    var isScreenLocked = false
    var coveredScreens: [Bool] = []
    private var clock: AnimationClock

    init(startingAt timestamp: CFTimeInterval) {
        clock = AnimationClock(startingAt: timestamp)
    }

    var canPlay: Bool { !isPaused && !isScreenAsleep && !isScreenLocked }

    func isPlaying(onScreen index: Int) -> Bool { canPlay && !coveredScreens[index] }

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
