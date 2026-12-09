import XCTest
@testable import RebornZuneCore

@MainActor
final class Wave3ScrubberTests: XCTestCase {
    func testPointerPositionMapsToClampedScrubTime() {
        XCTAssertEqual(ResonantScrubber.time(at: 50, width: 200, duration: 240), 60)
        XCTAssertEqual(ResonantScrubber.time(at: -10, width: 200, duration: 240), 0)
        XCTAssertEqual(ResonantScrubber.time(at: 250, width: 200, duration: 240), 240)
    }

    func testInvalidGeometryDoesNotProduceAnInvalidScrubTime() {
        XCTAssertEqual(ResonantScrubber.time(at: 50, width: 0, duration: 240), 0)
        XCTAssertEqual(ResonantScrubber.time(at: 50, width: 200, duration: 0), 0)
        XCTAssertEqual(ResonantScrubber.time(at: .nan, width: 200, duration: 240), 0)
        XCTAssertEqual(ResonantScrubber.time(at: 50, width: 200, duration: .infinity), 0)
    }

    func testHoverTooltipUsesThePointerTimeRatherThanPlaybackTime() {
        let hoverTime = ResonantScrubber.time(at: 150, width: 200, duration: 240)

        XCTAssertEqual(ResonantScrubber.formatTime(hoverTime), "3:00")
        XCTAssertNotEqual(ResonantScrubber.formatTime(hoverTime), ResonantScrubber.formatTime(30))
        XCTAssertEqual(ResonantScrubber.formatTime(-1), "0:00")
        XCTAssertEqual(ResonantScrubber.formatTime(.nan), "0:00")
    }

    func testScrubberGeometryMatchesDesignTokens() {
        XCTAssertEqual(ResonantScrubber.restingTrackHeight, 4)
        XCTAssertEqual(ResonantScrubber.trackHeight(hovering: false), 4)
        XCTAssertEqual(ResonantScrubber.trackHeight(hovering: true), 6)
        XCTAssertEqual(ResonantScrubber.thumbDiameter, 12)
        XCTAssertEqual(ResonantScrubber.hitTargetHeight, 24)
        XCTAssertEqual(ResonantScrubber.hitTargetHeight(hovering: false), 24)
        XCTAssertEqual(ResonantScrubber.hitTargetHeight(hovering: true), 24)
    }
}
