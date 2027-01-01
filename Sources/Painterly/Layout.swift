import CoreGraphics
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

    /// How much black there is on each side of the artwork, in the same units as the extent.
    var margin: SIMD2<Float> {
        SIMD2<Float>(artworkOriginPixels) / Float(artworkPixels.min())
    }

    /// The artwork and any fish outside it, in pixels from the canvas's top left.
    func movingAreas(with pond: Pond?) -> [CGRect] {
        let origin = CGPoint(x: artworkOriginPixels.x, y: artworkOriginPixels.y)
        let artwork = CGRect(origin: origin, size: CGSize(width: artworkPixels.x, height: artworkPixels.y))
        let pixelsPerUnit = CGFloat(artworkPixels.min())
        let toCanvas = CGAffineTransform(translationX: origin.x, y: origin.y).scaledBy(x: pixelsPerUnit, y: pixelsPerUnit)
        let canvas = artwork.insetBy(dx: -origin.x, dy: -origin.y)
        let fish = (pond?.koi ?? []).map { $0.box.applying(toCanvas).intersection(canvas) }
        return [artwork] + fish.filter { !artwork.contains($0) }
    }

    var extent: SIMD2<Float> {
        SIMD2<Float>(artworkPixels) / Float(artworkPixels.min())
    }
}
