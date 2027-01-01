import simd

struct Pond {
    static let stepsPerSecond = 60
    private static let lengths: [Float] = [0.25, 0.185, 0.15, 0.195, 0.16]

    let extent: SIMD2<Float>
    /// How far past each bank the fish can swim, in the same units as the extent.
    var margin = SIMD2<Float>()
    private(set) var koi: [Koi] = []
    private(set) var ripples: Ripples
    private var random: SeededRandom
    private var stepsTaken = 0
    private var untilNextSplash: Float = 0

    init(extent: SIMD2<Float>, seed: UInt64) {
        self.extent = extent
        ripples = Ripples(extent: extent)
        random = SeededRandom(state: seed)

        let count = Int((5 * extent.x * extent.y).rounded())
        for i in 0..<count {
            // Multiples of these two numbers spread out evenly instead of bunching up.
            let spread = SIMD2(0.7549, 0.5698) * Double(i) + 0.5
            let place = SIMD2<Float>(spread - floor(spread)) * 0.7 + 0.15
            koi.append(Koi(length: Self.lengths[i % Self.lengths.count], at: place * extent, using: &random))
        }
        // The fish start out straight, some with their tails on the bank. Let them settle in.
        for _ in 0..<10 * Self.stepsPerSecond { step() }
    }

    /// After a gap longer than the limit, the fish carry on from where they were.
    mutating func advance(to seconds: Double, catchingUp limit: Double = 60) {
        let wanted = Int(seconds * Double(Self.stepsPerSecond))
        stepsTaken = max(stepsTaken, wanted - Int(limit * Double(Self.stepsPerSecond)))
        while stepsTaken < wanted {
            step()
            stepsTaken += 1
        }
    }

    private mutating func step() {
        let seconds = 1 / Float(Self.stepsPerSecond)
        ripples.step()
        untilNextSplash -= seconds
        let neighbours = koi.map(\.asNeighbour)
        for i in koi.indices {
            var others = neighbours
            others.remove(at: i)
            let splash = koi[i].swim(for: seconds, in: extent, margin: margin, among: others, using: &random)
            // The whole pond shares one timer, or several fish would splash at once.
            if let splash, untilNextSplash <= 0 {
                ripples.splash(at: splash.position, strength: splash.strength)
                untilNextSplash = .random(in: 30...60, using: &random)
            }
        }
    }
}

/// SplitMix64. Swift's own generator can't be given a seed.
struct SeededRandom: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9e37_79b9_7f4a_7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
        z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
        return z ^ (z >> 31)
    }
}
