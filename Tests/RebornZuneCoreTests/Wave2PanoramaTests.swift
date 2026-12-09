import XCTest
@testable import RebornZuneCore

final class Wave2PanoramaTests: XCTestCase {
    func testArrowKeysAndPagerClampToAvailablePanels() {
        var panorama = ResonantPanoramaState(index: 1, panelCount: 4)

        panorama.move(.backward)
        XCTAssertEqual(panorama.index, 0)
        panorama.move(.backward)
        XCTAssertEqual(panorama.index, 0)

        panorama.selectPanel(3)
        XCTAssertEqual(panorama.index, 3)
        panorama.move(.forward)
        XCTAssertEqual(panorama.index, 3)

        panorama.updatePanelCount(2)
        XCTAssertEqual(panorama.index, 1)
        panorama.selectPanel(8)
        XCTAssertEqual(panorama.index, 1)
    }

    func testHorizontalScrollAccumulatesWithoutDoublePaging() {
        var panorama = ResonantPanoramaState(panelCount: 4)

        panorama.scroll(horizontalDelta: 20)
        XCTAssertEqual(panorama.index, 0)
        panorama.scroll(horizontalDelta: 40)
        XCTAssertEqual(panorama.index, 1)
        panorama.scroll(horizontalDelta: 1)
        XCTAssertEqual(panorama.index, 1, "Leftover delta must reset after a page change")
        panorama.scroll(horizontalDelta: -60)
        XCTAssertEqual(panorama.index, 0)
    }

    func testPagerHitTargetMeetsMinimum() {
        XCTAssertEqual(ResonantPanoramaState.pagerHitHeight, 28)
    }
}
