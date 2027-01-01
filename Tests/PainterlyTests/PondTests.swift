import simd
import Testing
@testable import Painterly

@Test(arguments: [SIMD2<Float>(1, 1), SIMD2(1.54, 1), SIMD2(1, 1.54), SIMD2(3.56, 1)])
func koiKeepSwimmingAndTurnAwayFromTheBank(extent: SIMD2<Float>) {
    var pond = Pond(extent: extent, seed: 1)
    var previous = pond.koi
    var travelled: Float = 0, nearBank = 0, looks = 0
    for second in 1...40 {
        pond.advance(to: Double(second))
        for (koi, before) in zip(pond.koi, previous) {
            let nose = koi.spine[0].position
            travelled += distance(nose, before.spine[0].position)
            nearBank += any(nose .< 0.04) || any(nose .> extent - 0.04) ? 1 : 0
            looks += 1
            #expect(koi.spine.allSatisfy { all($0.position .> -0.25) && all($0.position .< extent + 0.25) })
        }
        previous = pond.koi
    }
    #expect((0.07...0.11).contains(travelled / Float(looks)))
    #expect(nearBank * 50 <= looks)
}

private func isOutside(_ koi: Koi, _ pond: Pond) -> Bool {
    any(koi.spine[0].position .< 0) || any(koi.spine[0].position .> pond.extent)
}

@Test(arguments: [SIMD2<Float>(1.03, 0.5), SIMD2(0.52, 0.16)])
func koiRoamOverTheBlackAndComeBack(margin: SIMD2<Float>) {
    var pond = Pond(extent: SIMD2(1, 1), seed: 1)
    pond.margin = margin
    var secondsOut = 0, returns = 0
    for second in 1...400 {
        let wereOut = pond.koi.map { isOutside($0, pond) }
        pond.advance(to: Double(second))
        for (koi, wasOut) in zip(pond.koi, wereOut) {
            let nose = koi.spine[0].position
            #expect(all(nose .> -margin) && all(nose .< pond.extent + margin))
            returns += wasOut && !isOutside(koi, pond) ? 1 : 0
        }
        secondsOut += pond.koi.contains { isOutside($0, pond) } ? 1 : 0
    }
    #expect((120...320).contains(secondsOut))
    #expect(returns > 20)
}

@Test func koiSwimBackWhenTheBlackGoesAway() throws {
    var pond = Pond(extent: SIMD2(1, 1), seed: 1)
    pond.margin = SIMD2(1.03, 0.5)
    var tick = 0.0
    func isFarOut(_ koi: Koi) -> Bool { any(koi.spine[0].position .< -0.15) || any(koi.spine[0].position .> 1.15) }
    while !pond.koi.contains(where: isFarOut) {
        tick += 1
        try #require(tick < 6000)
        pond.advance(to: tick / 10)
    }
    pond.margin = .zero
    for _ in 1...150 {
        let before = pond.koi
        tick += 1
        pond.advance(to: tick / 10)
        for (koi, before) in zip(pond.koi, before) {
            #expect(distance(koi.spine[0].position, before.spine[0].position) < 0.03)
        }
    }
    #expect(!pond.koi.contains { isOutside($0, pond) })
}

@Test func koiHeadForTheirGoals() {
    var pond = Pond(extent: SIMD2(1, 1), seed: 1)
    var previous = pond.koi
    var travelled: Float = 0, gained: Float = 0
    for tick in 1...400 {
        pond.advance(to: Double(tick) / 10)
        for (koi, before) in zip(pond.koi, previous) where koi.goal == before.goal {
            let nose = koi.spine[0].position, noseBefore = before.spine[0].position
            travelled += distance(nose, noseBefore)
            gained += distance(noseBefore, koi.goal) - distance(nose, koi.goal)
        }
        previous = pond.koi
    }
    #expect(gained > 0.3 * travelled)
}

@Test func koiKeepOutOfEachOthersWay() {
    var pond = Pond(extent: SIMD2(1, 1), seed: 1)
    var touching = 0
    for second in 1...100 {
        pond.advance(to: Double(second))
        for (i, koi) in pond.koi.enumerated() {
            for other in pond.koi[(i + 1)...] {
                let gaps = koi.spine[0...9].flatMap { a in other.spine[0...9].map { distance(a.position, $0.position) } }
                touching += gaps.min()! < 0.045 ? 1 : 0
            }
        }
    }
    #expect(touching < 85)
}

@Test func koiBeatTheirTails() {
    var pond = Pond(extent: SIMD2(1, 1), seed: 7)
    var depths: [Float] = [], efforts: [Float] = [], beats: [Float] = [], tailAngles: [Float] = []
    for frame in 1...400 {
        pond.advance(to: Double(frame) / 20)
        let koi = pond.koi[0]
        depths.append(koi.depth)
        efforts.append(koi.effort)
        beats.append(koi.beat)
        tailAngles.append(simd_orient(koi.spine[6].direction, koi.spine[13].direction))
        for (front, joint) in zip(koi.spine, koi.spine.dropFirst()) {
            #expect(dot(joint.direction, normalize(front.position - joint.position)) > 0.9)
        }
        #expect((0..<(2 * .pi)).contains(koi.beat))
    }
    for (values, smallestChange) in [(depths, 0.2), (efforts, 0.1), (beats, 6)] as [([Float], Float)] {
        #expect(values.max()! - values.min()! > smallestChange)
    }
    let tailTravel = zip(tailAngles, tailAngles.dropFirst()).reduce(0) { $0 + abs($1.1 - $1.0) }
    #expect(tailTravel > 18)
    #expect(depths.allSatisfy { (0...1).contains($0) } && efforts.allSatisfy { (0...1).contains($0) })
}

@Test func fishSplashOneAtATimeAndNotOften() {
    var pond = Pond(extent: SIMD2(1.54, 1), seed: 1)
    var splashes: [Double] = []
    var isCalm = false
    for tick in 1...480 {
        let seconds = Double(tick) / 4
        pond.advance(to: seconds)
        let highest = pond.ripples.heights.reduce(0) { max($0, abs($1)) }
        if isCalm && highest > 0.15 { splashes.append(seconds) }
        isCalm = highest < 0.1 || (isCalm && highest <= 0.15)
    }
    #expect((2...4).contains(splashes.count))
    #expect(zip(splashes, splashes.dropFirst()).allSatisfy { $1 - $0 > 29 })
}

@Test func biggerPondsHaveMoreKoi() {
    #expect(Pond(extent: SIMD2(1, 1), seed: 1).koi.count == 5)
    #expect(Pond(extent: SIMD2(1.54, 1), seed: 1).koi.count == 8)
}

@Test func bodiesKeepTheirLengthAndMoveSmoothly() {
    var pond = Pond(extent: SIMD2(1, 1), seed: 2)
    var previous = pond.koi
    for step in 1...300 {
        pond.advance(to: (Double(step) + 0.5) / 60)
        for (koi, before) in zip(pond.koi, previous) {
            let segments = zip(koi.spine, koi.spine.dropFirst()).map { distance($0.position, $1.position) }
            #expect(abs(segments.reduce(0, +) - koi.length) < 0.001)
            #expect(zip(koi.spine, before.spine).allSatisfy { distance($0.position, $1.position) < 0.03 })
        }
        previous = pond.koi
    }
}

@Test func theSameSeedGivesTheSamePondAtAnyFrameRate() {
    var smooth = Pond(extent: SIMD2(1, 1), seed: 3), choppy = smooth, other = Pond(extent: SIMD2(1, 1), seed: 4)
    for frame in 1...180 { smooth.advance(to: Double(frame) / 60) }
    for frame in 1...45 { choppy.advance(to: Double(frame) / 15) }
    other.advance(to: 3)
    #expect(smooth.koi.map { $0.spine[0].position } == choppy.koi.map { $0.spine[0].position })
    #expect(smooth.ripples.heights == choppy.ripples.heights)
    #expect(smooth.koi[0].spine[0].position != other.koi[0].spine[0].position)
}

@Test func koiCarryOnFromWhereTheyWereAfterALongGap() {
    var pond = Pond(extent: SIMD2(1, 1), seed: 5)
    let before = pond.koi
    pond.advance(to: 1e9, catchingUp: 0.25)
    for (koi, before) in zip(pond.koi, before) {
        let moved = distance(koi.spine[0].position, before.spine[0].position)
        #expect(moved > 0 && moved < 0.06)
    }
}

@Test func ripplesSpreadEvenlyAndFade() {
    var ripples = Ripples(extent: SIMD2(1, 1))
    let middle = SIMD2<Float>(repeating: 40 / Ripples.cellsPerUnit)
    func height(_ x: Int, _ y: Int) -> Float { ripples.heights[y * ripples.width + x] }

    ripples.splash(at: middle, strength: 1)
    #expect(height(40, 40) > 0.4)
    #expect(height(60, 40) == 0)
    for _ in 1...40 { ripples.step() }
    #expect(abs(height(60, 40)) > 0.001)
    #expect(abs(height(60, 40) - height(20, 40)) < 1e-5)
    #expect(abs(height(60, 40) - height(40, 60)) < 1e-5)
    for _ in 1...1200 { ripples.step() }
    #expect(ripples.heights.allSatisfy { abs($0) < 0.01 })
}

@Test func splashesOnTheBankStayInsideTheGrid() {
    var ripples = Ripples(extent: SIMD2(1.5, 1))
    for place in [SIMD2<Float>(0, 0), SIMD2(1.5, 1), SIMD2(-3, 0.5), SIMD2(0.7, 9)] {
        ripples.splash(at: place, strength: 1)
        ripples.step()
    }
    #expect(ripples.heights.allSatisfy { $0.isFinite && abs($0) < 2 })
}
