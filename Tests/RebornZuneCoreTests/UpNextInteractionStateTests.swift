import XCTest
@testable import RebornZuneCore

final class UpNextInteractionStateTests: XCTestCase {
    func testOpenStateSurvivesWidthThresholdAndDismissalIsNarrowOnly() {
        var state = UpNextInteractionState()
        XCTAssertFalse(state.isOpen)
        XCTAssertEqual(UpNextInteractionState.railMinimumWindowWidth, 1200)
        XCTAssertEqual(state.surface(for: 1200), .rail)
        XCTAssertEqual(state.surface(for: 1199), .overlay)
        XCTAssertEqual(state.surface(for: 1080), .overlay)
        XCTAssertEqual(state.surface(for: 999), .overlay)

        state.toggle()
        XCTAssertTrue(state.isOpen)
        XCTAssertEqual(state.surface(for: 1199), .overlay)
        XCTAssertEqual(state.surface(for: 1200), .rail)

        state.dismissOverlay(at: 1200)
        XCTAssertTrue(state.isOpen)
        state.dismissOverlay(at: 1199)
        XCTAssertFalse(state.isOpen)
    }

    func testMiniPlayerCanReopenAnAlreadyOpenQueueWhenEnteringNowPlaying() {
        var state = UpNextInteractionState()
        state.toggle()

        state.open()

        XCTAssertTrue(state.isOpen)
    }

    func testEscapeClosesDrawerBeforeExitingNowPlaying() {
        var state = UpNextInteractionState()
        XCTAssertEqual(state.handleEscape(at: 1080), .exitNowPlaying)

        state.toggle()
        XCTAssertEqual(state.handleEscape(at: 1080), .dismissUpNext)
        XCTAssertFalse(state.isOpen)
        XCTAssertEqual(state.handleEscape(at: 1080), .exitNowPlaying)
    }

    func testEscapeFromRailExitsNowPlayingWithoutChangingRailState() {
        var state = UpNextInteractionState()
        state.toggle()

        XCTAssertEqual(state.handleEscape(at: 1200), .exitNowPlaying)
        XCTAssertTrue(state.isOpen)
    }
}
