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

    func testScrubberExternalFocusBindingControlsRingVisibility() {
        var visibility = ResonantFocusVisibility()

        visibility.keyboardFocusChanged(false)
        visibility.focusChanged(true, source: .deferred)
        XCTAssertTrue(visibility.isVisible, "the externally bound MiniPlayer scrubber must show its ring after Tab")

        visibility.keyPressed(focused: true)
        XCTAssertTrue(visibility.isVisible)

        visibility.focusChanged(false, source: .deferred)
        XCTAssertFalse(visibility.isVisible, "losing external focus must remove the ring")
    }

    func testDeferredTabFocusChangeKeepsNewPlaylistRingVisible() {
        var visibility = ResonantFocusVisibility()

        visibility.keyboardFocusChanged(false)
        visibility.focusChanged(true, source: .deferred)

        XCTAssertTrue(visibility.isVisible, "Tab must show the ring when SwiftUI delivers focus after the key event")
    }

    func testDeferredArrowFocusChangesKeepSortChipRingVisible() {
        var visibility = ResonantFocusVisibility()

        visibility.keyboardFocusChanged(true)
        visibility.focusChanged(false, source: .deferred)
        visibility.focusChanged(true, source: .deferred)

        XCTAssertTrue(visibility.isVisible, "moving between ARTIST and YEAR must not clear keyboard modality")
    }

    func testDeferredFocusChangeDoesNotInventKeyboardModality() {
        var visibility = ResonantFocusVisibility()

        visibility.focusChanged(true, source: .deferred)

        XCTAssertFalse(visibility.isVisible, "programmatic focus without keyboard input must not show a ring")
    }

    func testPointerFocusChangeClearsKeyboardModality() {
        var visibility = ResonantFocusVisibility()

        visibility.keyboardFocusChanged(true)
        visibility.focusChanged(false, source: .pointer)
        visibility.focusChanged(true, source: .pointer)

        XCTAssertFalse(visibility.isVisible, "mouse clicks must never restore the focus ring")
    }
}
