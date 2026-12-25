import XCTest
@testable import PuzzleCore

final class ExpeditionMapCameraTests: XCTestCase {
    func testEveryPlanetStartsVisibleAtActualViewportAndZoom() {
        let viewports = [(320.0, 360.0), (390.0, 650.0), (820.0, 440.0), (1024.0, 650.0)]
        for kind in Expedition.kinds {
            let point = Expedition.position(of: kind)
            for (width, height) in viewports {
                for scale in [0.5, 0.85, 1.6] {
                    for (coord, extent, viewport) in [(point.x, Expedition.mapWidth, width), (point.y, Expedition.mapHeight, height)] {
                        let content = extent * scale + 48
                        let anchor = ExpeditionMapCamera.anchor(point: coord, extent: extent, viewport: viewport, scale: scale, padding: 24)
                        XCTAssertTrue((0...1).contains(anchor))
                        let offset = max(0, content - viewport) * anchor
                        let position = coord * scale + 24 - offset + max(0, viewport - content) / 2
                        XCTAssertGreaterThan(position, 0, "\(kind), \(scale), \(viewport)")
                        XCTAssertLessThan(position, viewport, "\(kind), \(scale), \(viewport)")
                        if anchor > 0 && anchor < 1 && content > viewport {
                            XCTAssertEqual(position, viewport / 2, accuracy: 0.001)
                        }
                    }
                }
            }
        }
    }

    func testMapEdgesClampAndSmallContentCenters() {
        XCTAssertEqual(ExpeditionMapCamera.anchor(point: 0, extent: 1000, viewport: 390, scale: 1, padding: 24), 0)
        XCTAssertEqual(ExpeditionMapCamera.anchor(point: 1000, extent: 1000, viewport: 390, scale: 1, padding: 24), 1)
        XCTAssertEqual(ExpeditionMapCamera.anchor(point: 500, extent: 1000, viewport: 1200, scale: 1, padding: 24), 0.5)
    }
}
