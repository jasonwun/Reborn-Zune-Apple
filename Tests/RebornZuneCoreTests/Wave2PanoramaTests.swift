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

    func testIndependentArrowsUseTheExistingTargetAndSingleAlbumDoesNotPage() {
        var panorama = ResonantPanoramaState(index: 1, panelCount: 4)

        panorama.move(.forward)
        panorama.move(.forward)
        XCTAssertEqual(panorama.position, 3)
        panorama.move(.backward)
        XCTAssertEqual(panorama.position, 2)

        panorama.updatePanelCount(1)
        let position = panorama.position
        panorama.move(.forward)
        XCTAssertEqual(panorama.position, position)
        panorama.move(.backward)
        XCTAssertEqual(panorama.position, position)
    }

    func testWindowArrowPagingLeavesTextEditingAndSheetsAlone() {
        let left = HomeArrowKeyPolicy.direction(forKeyCode: 123)
        let right = HomeArrowKeyPolicy.direction(forKeyCode: 124)
        XCTAssertTrue(HomeArrowKeyPolicy.shouldHandle(
            direction: left, isTextEditing: false, isBlocked: false))
        XCTAssertTrue(HomeArrowKeyPolicy.shouldHandle(
            direction: right, isTextEditing: false, isBlocked: false))
        XCTAssertFalse(HomeArrowKeyPolicy.shouldHandle(
            direction: left, isTextEditing: true, isBlocked: false))
        XCTAssertFalse(HomeArrowKeyPolicy.shouldHandle(
            direction: right, isTextEditing: false, isBlocked: true))
        XCTAssertFalse(HomeArrowKeyPolicy.shouldHandle(
            direction: right, isTextEditing: false, isBlocked: false, isRepeat: true))
        XCTAssertFalse(HomeArrowKeyPolicy.shouldHandle(
            direction: right, isTextEditing: false, isBlocked: false, isControlFocused: true))
        XCTAssertNil(HomeArrowKeyPolicy.direction(forKeyCode: 125))
    }

    func testTwoAlbumLibraryKeepsNextPanelOnTheRight() {
        XCTAssertEqual(ResonantPanoramaState.relativePosition(
            index: 1, position: 0, panelCount: 2), 1)
        XCTAssertEqual(ResonantPanoramaState.relativePosition(
            index: 0, position: 1, panelCount: 2), -1)
        XCTAssertEqual(ResonantPanoramaState.relativePosition(
            index: 1, position: 0.5, panelCount: 2), 0.5)
        XCTAssertEqual(ResonantPanoramaState.relativePosition(
            index: 0, position: 0.5, panelCount: 2), -0.5)
    }

    func testEscapeRequiresAnActiveCancellableGestureAndPassesThroughControls() {
        XCTAssertTrue(HomeEscapeKeyPolicy.shouldHandle(
            isGestureActive: true, isTextEditing: false,
            isControlFocused: false, isBlocked: false))
        XCTAssertFalse(HomeEscapeKeyPolicy.shouldHandle(
            isGestureActive: false, isTextEditing: false,
            isControlFocused: false, isBlocked: false))
        XCTAssertFalse(HomeEscapeKeyPolicy.shouldHandle(
            isGestureActive: true, isTextEditing: false,
            isControlFocused: true, isBlocked: false))
        XCTAssertFalse(HomeEscapeKeyPolicy.shouldHandle(
            isGestureActive: true, isTextEditing: true,
            isControlFocused: false, isBlocked: false))
        XCTAssertFalse(HomeEscapeKeyPolicy.shouldHandle(
            isGestureActive: true, isTextEditing: false,
            isControlFocused: false, isBlocked: true))
    }

    func testPagerHitTargetMeetsMinimum() {
        XCTAssertEqual(ResonantPanoramaState.pagerHitHeight, 28)
    }
}
