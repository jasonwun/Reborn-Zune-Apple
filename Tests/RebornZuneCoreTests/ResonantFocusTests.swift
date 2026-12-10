import XCTest
@testable import RebornZuneCore

final class ResonantFocusTests: XCTestCase {
    func testFocusRingAppearsOnlyForKeyboardNavigation() {
        var visibility = ResonantFocusVisibility()

        visibility.focusChanged(true)
        XCTAssertFalse(visibility.isVisible, "pointer or programmatic focus must not show a ring")

        visibility.keyPressed(focused: true)
        XCTAssertTrue(visibility.isVisible)

        visibility.focusChanged(false)
        XCTAssertFalse(visibility.isVisible)
        visibility.focusChanged(true)
        XCTAssertTrue(visibility.isVisible, "keyboard modality persists across keyboard focus changes")

        visibility.pointerPressed()
        XCTAssertFalse(visibility.isVisible)
        visibility.focusChanged(false)
        visibility.focusChanged(true)
        XCTAssertFalse(visibility.isVisible, "a later mouse-driven focus change must not restore the ring")
    }

    func testKeyboardFocusChangeShowsRingBeforeKeyPressHandler() {
        var visibility = ResonantFocusVisibility()

        visibility.keyboardFocusChanged(true)

        XCTAssertTrue(visibility.isVisible)
    }

    func testKeyPressUsesCurrentExternalFocusValue() {
        var visibility = ResonantFocusVisibility()

        visibility.keyPressed(focused: true)
        XCTAssertTrue(visibility.isVisible, "an externally focused view must show its ring on keyboard input")

        visibility.keyPressed(focused: false)
        XCTAssertFalse(visibility.isVisible, "the externally supplied focus value must win over stale internal state")
    }
}
