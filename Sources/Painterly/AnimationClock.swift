import QuartzCore

struct AnimationClock {
    private var start: CFTimeInterval
    private var pausedAt: CFTimeInterval?

    init(startingAt timestamp: CFTimeInterval) {
        start = timestamp
    }

    var isPaused: Bool { pausedAt != nil }

    func seconds(at timestamp: CFTimeInterval) -> Double {
        (pausedAt ?? timestamp) - start
    }

    mutating func pause(at timestamp: CFTimeInterval) {
        pausedAt = pausedAt ?? timestamp
    }

    mutating func resume(at timestamp: CFTimeInterval) {
        guard let pausedAt else { return }
        start += timestamp - pausedAt
        self.pausedAt = nil
    }
}
