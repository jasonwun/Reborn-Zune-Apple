import XCTest
@testable import RebornZuneCore

final class Wave2PanoramaTests: XCTestCase {
    func testArrowKeysAndPagerWrapThroughAvailablePanels() {
        var panorama = ResonantPanoramaState(index: 1, panelCount: 4)

        panorama.move(.backward)
        XCTAssertEqual(panorama.index, 0)
        panorama.move(.backward)
        XCTAssertEqual(panorama.index, 3)

        panorama.selectPanel(0)
        XCTAssertEqual(panorama.index, 0)
        panorama.move(.backward)
        XCTAssertEqual(panorama.index, 3)
        panorama.move(.forward)
        XCTAssertEqual(panorama.index, 0)

        panorama.updatePanelCount(2)
        XCTAssertEqual(panorama.index, 0)
        panorama.selectPanel(8)
        XCTAssertEqual(panorama.index, 0)
    }

    func testPagerUsesTheShortestWrappedDirection() {
        var panorama = ResonantPanoramaState(index: 3, panelCount: 4)

        panorama.selectPanel(0)
        XCTAssertEqual(panorama.index, 0)
        XCTAssertEqual(panorama.position, 4)
        panorama.selectPanel(3)
        XCTAssertEqual(panorama.index, 3)
        XCTAssertEqual(panorama.position, 3)
    }

    func testHorizontalScrollAccumulatesWithoutDoublePaging() {
        var panorama = ResonantPanoramaState(panelCount: 4)

        panorama.scroll(horizontalDelta: 80)
        XCTAssertEqual(panorama.index, 0)
        panorama.scroll(horizontalDelta: 80)
        XCTAssertEqual(panorama.index, 1)
        panorama.scroll(horizontalDelta: 1)
        XCTAssertEqual(panorama.index, 1, "Leftover delta must reset after a page change")
        panorama.scroll(horizontalDelta: -160)
        XCTAssertEqual(panorama.index, 0)
    }

    func testPagerHitTargetMeetsMinimum() {
        XCTAssertEqual(ResonantPanoramaState.pagerHitHeight, 28)
    }
}
