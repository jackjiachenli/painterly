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
    #expect(Layout(canvasPixels: screen, size: .square(points: 5000), pixelsPerPoint: 2).artworkPixels == SIMD2(1912, 1912))
}

@Test func fillScreenUsesTheScreensShape() {
    let layout = Layout(canvasPixels: screen, size: .fillScreen, pixelsPerPoint: 2)
    #expect(layout.artworkOriginPixels == SIMD2(0, 0))
    #expect(abs(layout.extent.x - 2940.0 / 1912.0) < 1e-6 && layout.extent.y == 1)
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
