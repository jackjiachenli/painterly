import CoreGraphics
import Testing
@testable import Painterly

private let screen = SIMD2(2940, 1912)

@Test func squareDividesIntoWholeCells() {
    let layout = Layout(canvasPixels: SIMD2(960, 960), size: .square(points: 480), pixelsPerPoint: 2)
    #expect(layout.grid == SIMD2(120, 120))
    #expect(layout.pixelsPerCell == 8)
    #expect(layout.cellsBeforeArtwork == SIMD2(0, 0))
}

@Test(
    arguments: [
        ArtworkSize.square(points: 200), .square(points: 333), .square(points: 720), .square(points: 5000), .fillScreen,
    ], [1.0, 2.0])
func cellsStayTheSameSizeAndCoverTheCanvas(size: ArtworkSize, pixelsPerPoint: Double) {
    let layout = Layout(canvasPixels: screen, size: size, pixelsPerPoint: pixelsPerPoint)
    #expect(abs(layout.pixelsPerCell / pixelsPerPoint / Layout.pointsPerCell - 1) < 0.02)

    let gridStart = SIMD2<Double>(layout.artworkOriginPixels) - SIMD2<Double>(layout.cellsBeforeArtwork) * layout.pixelsPerCell
    let gridEnd = gridStart + SIMD2<Double>(layout.grid) * layout.pixelsPerCell
    #expect(gridStart.x <= 0 && gridStart.y <= 0)
    #expect(gridEnd.x >= Double(screen.x) && gridEnd.y >= Double(screen.y))
}

@Test func squareIsCentredAndFitsTheScreen() {
    let layout = Layout(canvasPixels: screen, size: .square(points: 480), pixelsPerPoint: 2)
    #expect(layout.artworkOriginPixels == SIMD2(990, 476))
    #expect(layout.margin == SIMD2(990.0 / 960, 476.0 / 960))
    #expect(Layout(canvasPixels: screen, size: .square(points: 5000), pixelsPerPoint: 2).artworkPixels == SIMD2(1912, 1912))
}

@Test func fillScreenUsesTheScreensShape() {
    let layout = Layout(canvasPixels: screen, size: .fillScreen, pixelsPerPoint: 2)
    #expect(layout.artworkOriginPixels == SIMD2(0, 0))
    #expect(abs(layout.extent.x - 2940.0 / 1912.0) < 1e-6 && layout.extent.y == 1)
}

@Test(arguments: [ArtworkSize.medium, .square(points: 956), .fillScreen])
func movingAreasStayOnTheScreen(size: ArtworkSize) {
    let layout = Layout(canvasPixels: screen, size: size, pixelsPerPoint: 2)
    let canvas = CGRect(x: 0, y: 0, width: screen.x, height: screen.y)
    var pond = Pond(extent: layout.extent, seed: 1)
    pond.margin = layout.margin
    var fishSeen = 0
    for second in 1...200 {
        pond.advance(to: Double(second))
        let areas = layout.movingAreas(with: pond)
        #expect(areas.allSatisfy { Coverage.areCovered([$0], by: [canvas]) && canvas.insetBy(dx: -1, dy: -1).contains($0) })
        fishSeen += areas.count - 1
    }
    #expect((fishSeen == 0) == (size == .fillScreen))
}

@Test(arguments: [1.0, 2.0])
func cellsStayPutOnScreenWhileTheSliderMoves(pixelsPerPoint: Double) {
    let canvas = SIMD2(Int(1470 * pixelsPerPoint), Int(956 * pixelsPerPoint))
    let pixelsPerCell = Int(Layout.pointsPerCell * pixelsPerPoint)
    func gridOffset(_ size: ArtworkSize) -> SIMD2<Int> {
        let layout = Layout(canvasPixels: canvas, size: size, pixelsPerPoint: pixelsPerPoint)
        #expect(layout.pixelsPerCell == Double(pixelsPerCell))
        return layout.artworkOriginPixels % pixelsPerCell
    }
    for points in stride(from: ArtworkSize.smallestSide, through: 956, by: 0.7) {
        #expect(gridOffset(.squareWithEvenCells(upTo: points)) == gridOffset(.medium))
    }
}
