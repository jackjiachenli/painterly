import simd

enum ArtworkSize: Equatable {
    case square(points: Double)
    case fillScreen

    static let small = square(points: 320)
    static let medium = square(points: 480)
    static let large = square(points: 720)

    static let smallestSide = 200.0

    /// Squares grow from the middle of the screen, so adding one cell would move them all by half
    /// a cell. Adding two at a time keeps every stroke where it is.
    static func squareWithEvenCells(upTo points: Double) -> ArtworkSize {
        let step = 2 * Layout.pointsPerCell
        return .square(points: (points / step).rounded(.down) * step)
    }
}

struct Layout {
    /// Big enough to see the shape of each stroke, small enough for the strokes to blend into
    /// a picture. It's the same at every artwork size, so bigger artwork gets more strokes.
    static let pointsPerCell = 4.0

    let artworkPixels: SIMD2<Int>
    let artworkOriginPixels: SIMD2<Int>
    let cellsAlongShortSide: Int
    let pixelsPerCell: Double
    let cellsBeforeArtwork: SIMD2<Int>
    let grid: SIMD2<Int>

    init(canvasPixels canvas: SIMD2<Int>, size: ArtworkSize, pixelsPerPoint: Double) {
        switch size {
        case .square(let points):
            let side = min(Int((points * pixelsPerPoint).rounded()), canvas.min())
            artworkPixels = SIMD2(side, side)
        case .fillScreen:
            artworkPixels = canvas
        }
        artworkOriginPixels = (canvas &- artworkPixels) / 2

        let shortSide = Double(artworkPixels.min())
        cellsAlongShortSide = Int((shortSide / pixelsPerPoint / Self.pointsPerCell).rounded())
        let pitch = shortSide / Double(cellsAlongShortSide)
        pixelsPerCell = pitch

        func cells(covering pixels: Int) -> Int { Int((Double(pixels) / pitch).rounded(.up)) }
        cellsBeforeArtwork = SIMD2(cells(covering: artworkOriginPixels.x), cells(covering: artworkOriginPixels.y))
        let remaining = canvas &- artworkOriginPixels
        grid = cellsBeforeArtwork &+ SIMD2(cells(covering: remaining.x), cells(covering: remaining.y))
    }

    var extent: SIMD2<Float> {
        SIMD2<Float>(artworkPixels) / Float(artworkPixels.min())
    }
}
