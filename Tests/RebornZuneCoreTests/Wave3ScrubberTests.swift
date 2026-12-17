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

    func testKeyboardFocusEmphasizesTrackWithoutRequiringPointerHover() {
        XCTAssertTrue(ResonantScrubber.isEmphasized(hovering: false, dragging: false, focused: true))
        XCTAssertTrue(ResonantScrubber.isEmphasized(hovering: true, dragging: false, focused: false))
        XCTAssertTrue(ResonantScrubber.isEmphasized(hovering: false, dragging: true, focused: false))
        XCTAssertFalse(ResonantScrubber.isEmphasized(hovering: false, dragging: false, focused: false))
        XCTAssertEqual(ResonantScrubber.trackHeight(resting: 3, active: 5, emphasized: true), 5)
        XCTAssertEqual(ResonantScrubber.trackHeight(resting: 3, active: 5, emphasized: false), 3)
    }

    func testSeekingRequiresAKnownPositiveFiniteDuration() {
        XCTAssertTrue(ResonantScrubber.isSeekingEnabled(duration: 252))
        XCTAssertFalse(ResonantScrubber.isSeekingEnabled(duration: 0))
        XCTAssertFalse(ResonantScrubber.isSeekingEnabled(duration: -1))
        XCTAssertFalse(ResonantScrubber.isSeekingEnabled(duration: .infinity))
        XCTAssertFalse(ResonantScrubber.isSeekingEnabled(duration: .nan))
    }

    func testDragCancellationRestoresOriginalTimeWithoutCommitting() {
        var session = ResonantScrubberDragSession()
        session.begin(currentTime: 30, at: 90)
        session.update(to: 180)

        XCTAssertEqual(session.displayedTime(fallback: 30), 180)
        XCTAssertEqual(session.cancel(), 30)
        XCTAssertTrue(session.isActive)
        XCTAssertTrue(session.isCancelled)
        session.update(to: 240)
        XCTAssertEqual(session.displayedTime(fallback: 30), 30)
        XCTAssertNil(session.end())
        XCTAssertFalse(session.isActive)

        session.begin(currentTime: 30, at: 60)
        XCTAssertFalse(session.isCancelled)
        XCTAssertEqual(session.displayedTime(fallback: 30), 60)
    }

    func testClickAndDragCommitOnlyOnReleaseAndClampThroughTimeMapping() {
        var click = ResonantScrubberDragSession()
        click.begin(currentTime: 30, at: ResonantScrubber.time(at: 150, width: 200, duration: 240))
        XCTAssertEqual(click.displayedTime(fallback: 30), 180)
        XCTAssertEqual(click.end(), 180)

        var drag = ResonantScrubberDragSession()
        drag.begin(currentTime: 30, at: ResonantScrubber.time(at: -20, width: 200, duration: 240))
        drag.update(to: ResonantScrubber.time(at: 220, width: 200, duration: 240))
        XCTAssertEqual(drag.displayedTime(fallback: 30), 240)
        XCTAssertEqual(drag.end(), 240)
        XCTAssertNil(drag.end())
    }

    func testHourDurationsAndVoiceOverValueIncludeHoursAndTotal() {
        XCTAssertEqual(ResonantScrubber.formatTime(3_600), "1:00:00")
        XCTAssertEqual(ResonantScrubber.accessibilityValue(currentTime: 60, duration: 252), "1:00 / 4:12")
        XCTAssertEqual(ResonantScrubber.accessibilityValue(currentTime: 3_600, duration: 4_000), "1:00:00 / 1:06:40")
    }

    func testFocusRingClearsThumbAndActiveTrackWithinHitTarget() {
        let mini = ResonantScrubber.focusRingSize(
            trackWidth: 196, activeTrackHeight: 5, thumbDiameter: 10)
        XCTAssertEqual(mini, CGSize(width: 214, height: 18))
        XCTAssertEqual((mini.height - 2 * ResonantButtonStyle.focusRingWidth - 10) / 2, 2)
        XCTAssertLessThanOrEqual(mini.height, MiniPlayerLayout.scrubberHitTargetHeight)

        let nowPlaying = ResonantScrubber.focusRingSize(
            trackWidth: 500, activeTrackHeight: 6, thumbDiameter: 12)
        XCTAssertEqual(nowPlaying, CGSize(width: 520, height: 20))
        XCTAssertLessThanOrEqual(nowPlaying.height, ResonantScrubber.hitTargetHeight)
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
