import Foundation

struct Ripples {
    static let cellsPerUnit: Float = 80

    let width: Int
    let height: Int
    private(set) var heights: [Float]
    private var previous: [Float]
    private let damping: [Float]

    init(extent: SIMD2<Float>) {
        width = Int((extent.x * Self.cellsPerUnit).rounded())
        height = Int((extent.y * Self.cellsPerUnit).rounded())
        heights = Array(repeating: 0, count: width * height)
        previous = heights

        let fadingCells: Float = 10
        var damping: [Float] = []
        for y in 0..<height {
            for x in 0..<width {
                let toBank = Float(min(x, width - 1 - x, y, height - 1 - y))
                let t = min(toBank / fadingCells, 1)
                damping.append(0.9 + 0.093 * t * t * (3 - 2 * t))
            }
        }
        self.damping = damping
    }

    mutating func splash(at position: SIMD2<Float>, strength: Float) {
        let middle = position * Self.cellsPerUnit
        let reach: Float = 6
        let left = max(1, Int(middle.x - reach)), right = min(width - 2, Int(middle.x + reach))
        let top = max(1, Int(middle.y - reach)), bottom = min(height - 2, Int(middle.y + reach))
        guard left <= right, top <= bottom else { return }
        for y in top...bottom {
            for x in left...right {
                let away = SIMD2(Float(x), Float(y)) - middle
                heights[y * width + x] += 0.42 * strength * exp(-0.19 * (away * away).sum())
            }
        }
    }

    mutating func step() {
        heights.withUnsafeBufferPointer { now in
            // The heights before last aren't needed again, so the next ones replace them.
            previous.withUnsafeMutableBufferPointer { next in
                for y in 1..<height - 1 {
                    for i in y * width + 1..<(y + 1) * width - 1 {
                        let around = now[i - 1] + now[i + 1] + now[i - width] + now[i + width]
                        next[i] = (now[i] + around / 4 - next[i]) * damping[i]
                    }
                }
            }
        }
        swap(&heights, &previous)
    }
}
