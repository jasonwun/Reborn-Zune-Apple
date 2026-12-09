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

    func testButtonTitlesPreserveCJKAndDisableTracking() {
        let pureCJK = ResonantButton("夜の音楽", variant: .primary, size: .m) {}
        let mixed = ResonantButton("Play 夜の音楽", variant: .secondary, size: .m) {}
        let latin = ResonantButton("Play album", variant: .ghost, size: .m) {}

        XCTAssertEqual(pureCJK.displayTitle, "夜の音楽")
        XCTAssertEqual(pureCJK.tracking, 0)
        XCTAssertEqual(mixed.displayTitle, "Play 夜の音楽")
        XCTAssertEqual(mixed.tracking, 0)
        XCTAssertEqual(latin.displayTitle, "PLAY ALBUM")
        XCTAssertEqual(latin.tracking, 1.76, accuracy: 0.000_001)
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

    func testUpNextTrackRowUsesOnArtPalette() {
        let palette = ResonantTrackRow.Palette.onArt

        XCTAssertEqual(palette.title(playing: false, disabled: false), ResonantColorTokens.OnArt.v100)
        XCTAssertEqual(palette.secondary(disabled: false), ResonantColorTokens.OnArt.v72)
        XCTAssertEqual(palette.duration(disabled: false), ResonantColorTokens.OnArt.v55)
        XCTAssertEqual(palette.title(playing: false, disabled: true), ResonantColorTokens.OnArt.v40)
        XCTAssertEqual(palette.secondary(disabled: true), ResonantColorTokens.OnArt.v40)
        XCTAssertEqual(palette.duration(disabled: true), ResonantColorTokens.OnArt.v40)
        XCTAssertEqual(palette.divider, ResonantColorTokens.OnArt.v12)
        XCTAssertEqual(palette.hoverBackground, ResonantColorTokens.OnArt.v05)
        XCTAssertEqual(palette.title(playing: true, disabled: false), .accent)
    }

    func testTrackRowUsesStableGeometryAcrossInteractionStates() {
        XCTAssertEqual(ResonantTrackRow.Variant.album.rowHeight, 56)
        XCTAssertEqual(ResonantTrackRow.Variant.upNext.rowHeight, 44)
        XCTAssertEqual(ResonantTrackRow.Variant.search.coverSize, 48)
        XCTAssertEqual(ResonantTrackRow.Variant.playlist.coverSize, 40)
        XCTAssertEqual(ResonantTrackRow.horizontalInset(hovering: false), 0)
        XCTAssertEqual(ResonantTrackRow.horizontalInset(hovering: true), 0)
        XCTAssertEqual(ResonantTrackRow.contentLeadingInset, 8)
    }
}
