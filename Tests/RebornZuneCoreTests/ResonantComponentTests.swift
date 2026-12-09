import XCTest
@testable import RebornZuneCore

@MainActor
final class ResonantComponentTests: XCTestCase {
    func testButtonSizesMatchDesignSystem() {
        XCTAssertEqual(ResonantButtonStyle.Size.s.height, 28)
        XCTAssertEqual(ResonantButtonStyle.Size.s.horizontalPadding, 12)
        XCTAssertEqual(ResonantButtonStyle.Size.s.textStyle, .labelM)
        XCTAssertEqual(ResonantButtonStyle.Size.m.height, 36)
        XCTAssertEqual(ResonantButtonStyle.Size.m.horizontalPadding, 20)
        XCTAssertEqual(ResonantButtonStyle.Size.m.textStyle, .labelM)
        XCTAssertEqual(ResonantButtonStyle.Size.l.height, 44)
        XCTAssertEqual(ResonantButtonStyle.Size.l.horizontalPadding, 28)
        XCTAssertEqual(ResonantButtonStyle.Size.l.textStyle, .labelL)
    }

    func testPrimaryButtonInteractionStates() {
        XCTAssertEqual(
            ResonantButtonStyle.appearance(for: .primary),
            ResonantButtonAppearance(background: .accent, foreground: .onAccent, border: nil)
        )
        XCTAssertEqual(
            ResonantButtonStyle.appearance(for: .primary, hovering: true).background,
            .accentHover
        )
        let pressed = ResonantButtonStyle.appearance(for: .primary, hovering: true, pressed: true)
        XCTAssertEqual(pressed.background, .accentPressed)
        XCTAssertEqual(pressed.verticalOffset, 1)
        XCTAssertEqual(
            ResonantButtonStyle.appearance(for: .primary, enabled: false),
            ResonantButtonAppearance(background: .ink4, foreground: .ink3, border: nil)
        )
    }

    func testSecondaryAndGhostInteractionStates() {
        XCTAssertEqual(
            ResonantButtonStyle.appearance(for: .secondary),
            ResonantButtonAppearance(background: nil, foreground: .ink, border: .ink4)
        )
        XCTAssertEqual(
            ResonantButtonStyle.appearance(for: .secondary, hovering: true),
            ResonantButtonAppearance(background: .surfaceHover, foreground: .ink, border: .ink2)
        )
        XCTAssertEqual(
            ResonantButtonStyle.appearance(for: .secondary, pressed: true).background,
            .surfaceElevated
        )
        XCTAssertEqual(ResonantButtonStyle.appearance(for: .ghost).foreground, .ink2)
        XCTAssertEqual(ResonantButtonStyle.appearance(for: .ghost, hovering: true).foreground, .ink)
        XCTAssertEqual(ResonantButtonStyle.appearance(for: .ghost, pressed: true).foreground, .accent)
        XCTAssertEqual(ResonantButtonStyle.appearance(for: .ghost, enabled: false).foreground, .ink3)
    }

    func testFocusRingIsOuterInkStroke() {
        XCTAssertEqual(ResonantButtonStyle.focusRingWidth, 2)
        XCTAssertEqual(ResonantButtonStyle.focusRingOffset, 2)
        XCTAssertEqual(ResonantColorTokens.focusRing, .ink)
    }

    func testTrackRowUsesStableGeometryAcrossInteractionStates() {
        XCTAssertEqual(ResonantTrackRow.Variant.album.rowHeight, 56)
        XCTAssertEqual(ResonantTrackRow.Variant.upNext.rowHeight, 44)
        XCTAssertEqual(ResonantTrackRow.Variant.search.coverSize, 48)
        XCTAssertEqual(ResonantTrackRow.Variant.playlist.coverSize, 40)
        XCTAssertEqual(ResonantTrackRow.horizontalInset(hovering: false), 0)
        XCTAssertEqual(ResonantTrackRow.horizontalInset(hovering: true), 0)
    }
}
