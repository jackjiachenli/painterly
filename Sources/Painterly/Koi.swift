import Foundation
import simd

/// Positions are measured like a scene's: (0, 0) is the top left of the pond, and its shorter side
/// is one unit long. Headings are in radians, clockwise from pointing right.
struct Koi {
    struct Joint {
        var position: SIMD2<Float>
        var direction: SIMD2<Float>  // towards the nose
    }

    struct Splash {
        let position: SIMD2<Float>
        let strength: Float
    }

    struct Neighbour {
        let shoulders: SIMD2<Float>
        let depth: Float
    }

    static let jointCount = 15
    private static let segmentCount = jointCount - 1

    let length: Float
    private(set) var depth: Float  // 0 is at the surface, 1 is at the bottom
    private(set) var effort: Float = 0.4  // 0 to 1
    private(set) var beat: Float  // where the tail is in its swing, 0 to 2π
    private(set) var spine: [Joint] = []  // nose first

    private var head: SIMD2<Float>
    private var heading: Float
    private var turnRate: Float = 0
    private var speed: Float = 0.1
    private var trail: [(position: SIMD2<Float>, heading: Float)]

    private(set) var goal: SIMD2<Float>
    private var wander: Float = 0
    private var wanderGoal: Float = 0
    private var cruiseSpeed: Float = 0.1
    private var depthGoal: Float = 0.2

    private var untilNewGoal: Float = 0
    private var untilNewWander: Float = 0
    private var untilNewSpeed: Float = 0
    private var untilNewDepth: Float = 0

    init(length: Float, at position: SIMD2<Float>, using random: inout some RandomNumberGenerator) {
        self.length = length
        let heading = Float.random(in: -.pi ... .pi, using: &random)
        let segment = length / Float(Self.segmentCount)
        trail = (0..<Self.jointCount).map { (position - direction(heading) * segment * Float($0), heading) }
        head = position
        goal = position
        self.heading = heading
        depth = .random(in: 0.05...0.4, using: &random)
        beat = .random(in: 0...(2 * .pi), using: &random)
        layOutSpine()
    }

    private var segment: Float { length / Float(Self.segmentCount) }

    /// A box around the whole fish, with room for its fins and tail, in the same units as the pond.
    var box: CGRect {
        let places = spine.map(\.position)
        let topLeft = places.reduce(places[0], simd_min), size = places.reduce(places[0], simd_max) - topLeft
        let fins = CGFloat(0.25 * length)
        return CGRect(
            x: CGFloat(topLeft.x), y: CGFloat(topLeft.y), width: CGFloat(size.x), height: CGFloat(size.y)
        ).insetBy(dx: -fins, dy: -fins)
    }

    var asNeighbour: Neighbour { Neighbour(shoulders: trail[3].position, depth: depth) }

    mutating func swim(
        for seconds: Float, in pond: SIMD2<Float>, margin: SIMD2<Float>, among others: [Neighbour],
        using random: inout some RandomNumberGenerator
    ) -> Splash? {
        changeMind(after: seconds, in: pond, margin: margin, among: others, using: &random)
        steer(for: seconds, in: pond, margin: margin, among: others)
        dragBody()
        let isFlicking = beatTailAndMaybeFlick(for: seconds)
        layOutSpine()

        let tail = spine[Self.jointCount - 2].position
        guard isFlicking, all(tail .> 0.075), all(tail .< pond - 0.075) else { return nil }
        return Splash(position: tail, strength: .random(in: 0.54...0.82, using: &random))
    }

    private mutating func changeMind(
        after seconds: Float, in pond: SIMD2<Float>, margin: SIMD2<Float>, among others: [Neighbour],
        using random: inout some RandomNumberGenerator
    ) {
        untilNewGoal -= seconds
        if untilNewGoal <= 0 || distance(goal, head) < 0.09 {
            chooseGoal(in: pond, margin: margin, among: others, using: &random)
            untilNewGoal = .random(in: 2.2...6.7, using: &random)
        }
        untilNewWander -= seconds
        if untilNewWander <= 0 {
            wanderGoal = .random(in: -0.55...0.55, using: &random)
            untilNewWander = .random(in: 1.1...2.65, using: &random)
        }
        untilNewSpeed -= seconds
        if untilNewSpeed <= 0 {
            let isGliding = Int.random(in: 0..<4, using: &random) == 0
            cruiseSpeed = .random(in: isGliding ? 0.038...0.064 : 0.081...0.148, using: &random)
            untilNewSpeed = .random(in: isGliding ? 0.5...1.5 : 1.2...3.8, using: &random)
        }
        untilNewDepth -= seconds
        if untilNewDepth <= 0 {
            depthGoal = .random(in: 0.02...0.83, using: &random)
            untilNewDepth = .random(in: 1.8...6, using: &random)
        }
    }

    private mutating func chooseGoal(
        in pond: SIMD2<Float>, margin: SIMD2<Float>, among others: [Neighbour],
        using random: inout some RandomNumberGenerator
    ) {
        let fromEdge: Float = 0.07
        let smallestMarginToLeave: Float = 0.2, chanceOfLeaving: Float = 0.3
        let isLeaving = margin.max() > smallestMarginToLeave && .random(in: 0..<1, using: &random) < chanceOfLeaving
        let reach = isLeaving ? margin : .zero
        for attempt in 1...12 {
            goal = SIMD2(
                .random(in: fromEdge - reach.x...pond.x + reach.x - fromEdge, using: &random),
                .random(in: fromEdge - reach.y...pond.y + reach.y - fromEdge, using: &random))
            let away = distance(goal, head)
            let isAhead = dot(goal - head, direction(heading)) > -0.45 * away
            let isCrowded = others.contains { distance($0.shoulders, goal) < 0.3 }
            let isInPond = all(goal .>= 0) && all(goal .<= pond)
            if away > 0.26 && !isCrowded && isInPond != isLeaving && (isAhead || attempt > 5) { return }
        }
    }

    private mutating func steer(
        for seconds: Float, in pond: SIMD2<Float>, margin: SIMD2<Float>, among others: [Neighbour]
    ) {
        wander += (wanderGoal - wander) * easing(1.65, seconds)
        let toGoal = goal - head
        var aim = direction(atan2(toGoal.y, toGoal.x) + wander)

        let personalSpace: Float = 0.26
        for other in others {
            let away = head - other.shoulders
            let gap = simd.length(away)
            guard gap < personalSpace, gap > 0 else { continue }
            let closeness = (1 - gap / personalSpace) * (1 - abs(other.depth - depth))
            aim += away / gap * 2.3 * closeness
        }

        let lookingAt = head + direction(heading) * (0.069 + 0.68 * speed)
        let nearEdge: Float = 0.132
        let pastTopLeft = simd_max(nearEdge - margin - lookingAt, .zero)
        let pastBottomRight = simd_max(lookingAt - (pond + margin - nearEdge), .zero)
        let edgePush = pastTopLeft - pastBottomRight
        aim += edgePush * 20

        var turn = shortestTurn(from: heading, to: atan2(aim.y, aim.x))
        // When the aim is almost straight behind, left and right are as good as each other.
        // Keep turning the same way, or the fish would dither between them.
        if abs(turn) > 2.65 && abs(turnRate) > 0.3 {
            turn = turnRate < 0 ? -abs(turn) : abs(turn)
        }
        turnRate += (1.32 * tanh(1.18 * turn) - turnRate) * easing(3.7, seconds)
        heading = shortestTurn(from: 0, to: heading + turnRate * seconds)

        let wantedSpeed = cruiseSpeed / (1 + 0.31 * abs(turnRate) + 6 * simd.length(edgePush))
        speed += (wantedSpeed - speed) * easing(1.9, seconds)
        // The margin can shrink around a fish, so let it swim back instead of dragging it.
        let closestToEdge: Float = 0.02
        let topLeft = simd_min(closestToEdge - margin, head)
        let bottomRight = simd_max(pond + margin - closestToEdge, head)
        head = simd_clamp(head + direction(heading) * speed * seconds, topLeft, bottomRight)
        depth += (depthGoal - depth) * easing(0.85, seconds)
    }

    private mutating func dragBody() {
        trail[0] = (head, heading)
        for i in 1..<Self.jointCount {
            let front = trail[i - 1]
            let pull = front.position - trail[i].position
            let mostBend = 0.045 + 0.23 * Float(i) / Float(Self.segmentCount)
            let bend = shortestTurn(from: front.heading, to: atan2(pull.y, pull.x))
            let heading = front.heading + simd_clamp(bend, -mostBend, mostBend)
            trail[i] = (front.position - direction(heading) * segment, heading)
        }
    }

    private mutating func layOutSpine() {
        let headings = (1..<Self.jointCount).map { trail[$0].heading + bend(at: Float($0) / Float(Self.segmentCount)) }
        var position = head
        spine = (0..<Self.jointCount).map { i in
            if i > 0 { position -= direction(headings[i - 1]) * segment }
            let front = headings[max(i - 1, 0)], back = headings[min(i, headings.count - 1)]
            return Joint(position: position, direction: direction((front + back) / 2))
        }
    }

    private func bend(at along: Float) -> Float {
        let phase = beat - 5.56 * along
        let size = (0.41 + 0.47 * effort) * (0.071 + 0.34 * along + 0.63 * along * along)
        let wave = size * (sin(phase) + 0.073 * sin(2 * phase + 0.81))
        let leanIntoTurn = -0.105 * simd_clamp(turnRate, -1, 1) * sin(.pi * along)
        return wave + leanIntoTurn
    }

    private mutating func beatTailAndMaybeFlick(for seconds: Float) -> Bool {
        let wantedEffort = min(1, 4.85 * speed + 0.15 * abs(turnRate))
        effort += (wantedEffort - effort) * easing(4, seconds)
        beat += (1.82 + 2.92 * effort + 6 * speed) * seconds

        guard beat >= 2 * .pi else { return false }
        beat -= 2 * .pi
        return effort > 0.24 && depth < 0.5
    }
}

private func direction(_ heading: Float) -> SIMD2<Float> {
    SIMD2(cos(heading), sin(heading))
}

private func shortestTurn(from: Float, to: Float) -> Float {
    remainder(to - from, 2 * .pi)
}

/// How much of the way to go in this many seconds. Two short steps go as far as one long one.
private func easing(_ rate: Float, _ seconds: Float) -> Float {
    1 - exp(-rate * seconds)
}
