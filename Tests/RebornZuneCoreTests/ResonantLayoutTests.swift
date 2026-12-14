import XCTest
import SwiftUI

@testable import RebornZuneCore

/// M15.1 — pins the screen-fixed macOS scale (anchor, clamps,
/// monotonicity in **screen** width) and guards the unwired default
/// against regression.
final class ResonantLayoutTests: XCTestCase {

    func testHiddenTitleBarDragAndTrafficLightTokens() {
        XCTAssertEqual(ResonantWindowTokens.titlebarDragHeight, 28)
        XCTAssertEqual(ResonantWindowTokens.trafficLightClearX, 96)
    }

    // MARK: - mac(screen:) anchor

    func testMacScaleAnchorsAtDesignWidth() {
        let l = ResonantLayout.mac(screen: CGSize(width: 1440, height: 900))
        XCTAssertEqual(l.displayFontScale, 1.0, accuracy: 1e-9,
                       "displayFontScale must be exactly 1.0 at the 1440pt design width")
        XCTAssertEqual(l.textScale, 1.0, accuracy: 1e-9,
                       "textScale must be exactly 1.0 at the 1440pt design width")
        XCTAssertEqual(l.windowScale, 1.0, accuracy: 1e-9)
    }

    func testMacScaleOn1512Screen() {
        // The owner's 14" MacBook Pro: 1512pt → 1.05.
        let l = ResonantLayout.mac(screen: CGSize(width: 1512, height: 982))
        XCTAssertEqual(l.displayFontScale, 1.05, accuracy: 1e-9)
        XCTAssertEqual(l.windowScale, 1.05, accuracy: 1e-9)
        XCTAssertEqual(l.textScale, 1.05, accuracy: 1e-9)
    }

    // MARK: - mac(screen:) clamps

    func testMacScaleLowerClamp() {
        // 1280pt screen: raw 0.888… → clamps to 0.9.
        let small = ResonantLayout.mac(screen: CGSize(width: 1280, height: 800))
        XCTAssertEqual(small.displayFontScale, 0.9, accuracy: 1e-9)
        XCTAssertEqual(small.textScale, 0.9, accuracy: 1e-9)
        XCTAssertEqual(small.windowScale, 0.9, accuracy: 1e-9)

        let tiny = ResonantLayout.mac(screen: CGSize(width: 1024, height: 640))
        XCTAssertEqual(tiny.displayFontScale, 0.9, accuracy: 1e-9)
    }

    func testMacScaleUpperClamp() {
        // 1920pt: raw 1.333… → clamps to 1.15; text clamps at 1.1.
        let wide = ResonantLayout.mac(screen: CGSize(width: 1920, height: 1080))
        XCTAssertEqual(wide.displayFontScale, 1.15, accuracy: 1e-9)
        XCTAssertEqual(wide.textScale, 1.1, accuracy: 1e-9)

        let ultra = ResonantLayout.mac(screen: CGSize(width: 5120, height: 2880))
        XCTAssertEqual(ultra.displayFontScale, 1.15, accuracy: 1e-9)
        XCTAssertEqual(ultra.textScale, 1.1, accuracy: 1e-9)
    }

    func testMacScaleClampBoundariesAreExact() {
        // display/window hit their clamps at exactly 1440 × 0.9 = 1296
        // and 1440 × 1.15 = 1656.
        XCTAssertEqual(ResonantLayout.mac(screen: CGSize(width: 1296, height: 810)).displayFontScale,
                       0.9, accuracy: 1e-9)
        XCTAssertEqual(ResonantLayout.mac(screen: CGSize(width: 1656, height: 900)).displayFontScale,
                       1.15, accuracy: 1e-9)
        // text hits its 1.1 cap at 1440 × 1.1 = 1584.
        XCTAssertEqual(ResonantLayout.mac(screen: CGSize(width: 1584, height: 900)).textScale,
                       1.1, accuracy: 1e-9)
    }

    // MARK: - mac(screen:) monotonicity + token relationships

    func testMacScaleIsMonotonicAcrossRange() {
        var prevDisplay: CGFloat = 0
        var prevText: CGFloat = 0
        var width: CGFloat = 800
        while width <= 2600 {
            let l = ResonantLayout.mac(screen: CGSize(width: width, height: 800))
            XCTAssertGreaterThanOrEqual(l.displayFontScale, prevDisplay,
                                        "displayFontScale regressed at screen width \(width)")
            XCTAssertGreaterThanOrEqual(l.textScale, prevText,
                                        "textScale regressed at screen width \(width)")
            prevDisplay = l.displayFontScale
            prevText = l.textScale
            width += 25
        }
    }

    func testMacWindowScaleTracksDisplayScale() {
        // The elastic-fossil token must equal displayFontScale on Mac.
        for w in [1024, 1296, 1440, 1512, 1656, 1920] as [CGFloat] {
            let l = ResonantLayout.mac(screen: CGSize(width: w, height: 800))
            XCTAssertEqual(l.windowScale, l.displayFontScale, accuracy: 1e-9,
                           "windowScale diverged from displayFontScale at screen width \(w)")
        }
    }

    func testMacScaleDoesNotDependOnScreenHeight() {
        // Tokens are a function of screen width only.
        for h in [600, 900, 1440] as [CGFloat] {
            let l = ResonantLayout.mac(screen: CGSize(width: 1512, height: h))
            XCTAssertEqual(l.displayFontScale, 1.05, accuracy: 1e-9)
        }
    }

    func testBrowseScreensUseSharedBreakpointGutters() {
        let cases: [(CGFloat, CGFloat)] = [
            (900, 32), (999, 32), (1000, 40),
            (1120, 40), (1279, 40), (1280, 56), (1440, 56),
        ]
        for (width, expected) in cases {
            XCTAssertEqual(ResonantWindowTokens.gutter(windowWidth: width), expected)
            XCTAssertEqual(MacSearchGridLayout.gutter(windowWidth: width), expected)
            XCTAssertEqual(HomeHeroMetrics(windowSize: CGSize(width: width, height: 900)).gutter, expected)
        }
    }

    func testBrowseGridsShareWidthColumnsAndFocusClearance() {
        let cases: [(CGFloat, CGFloat, Int)] = [
            (900, 836, 4), (1120, 1040, 5), (1440, 1328, 6),
        ]
        for (windowWidth, gridWidth, columns) in cases {
            XCTAssertEqual(AlbumGridLayout.gridWidth(windowWidth: windowWidth), gridWidth)
            XCTAssertEqual(MacSearchGridLayout.gridWidth(windowWidth: windowWidth), gridWidth)
            XCTAssertEqual(AlbumGridLayout.columnCount(windowWidth: windowWidth), columns)
            XCTAssertEqual(MacSearchGridLayout.columnCount(windowWidth: windowWidth), columns)
            let columnWidth = (gridWidth - CGFloat(columns - 1) * AlbumGridLayout.columnGap) / CGFloat(columns)
            XCTAssertGreaterThanOrEqual(columnWidth, AlbumGridLayout.minimumCardWidth)
            XCTAssertLessThanOrEqual(columnWidth, AlbumGridLayout.maximumCardWidth)
            XCTAssertEqual(
                columnWidth * CGFloat(columns) + CGFloat(columns - 1) * AlbumGridLayout.columnGap,
                gridWidth,
                accuracy: 0.000_001
            )
            let viewportWidth = gridWidth + 2 * AlbumGridLayout.focusClearance
            XCTAssertEqual(viewportWidth - 2 * AlbumGridLayout.focusClearance, gridWidth)
        }
        XCTAssertEqual(AlbumGridLayout.focusClearance, 4)
        XCTAssertEqual(AlbumGridLayout.columnGap, 24)
        XCTAssertEqual(AlbumGridLayout.rowGap, 40)
        XCTAssertEqual(MacSearchGridLayout.horizontalContentPadding, AlbumGridLayout.focusClearance)
        XCTAssertEqual(MacSearchGridLayout.rowGap, AlbumGridLayout.rowGap)
    }

    func testSearchCardGridUsesResponsiveGuttersAndActualGridWidth() {
        XCTAssertEqual(MacSearchGridLayout.gutter(windowWidth: 900), 32)
        XCTAssertEqual(MacSearchGridLayout.gutter(windowWidth: 1000), 40)
        XCTAssertEqual(MacSearchGridLayout.gutter(windowWidth: 1280), 56)
        XCTAssertEqual(MacSearchGridLayout.gridWidth(windowWidth: 900), 836)
        XCTAssertEqual(MacSearchGridLayout.columnCount(windowWidth: 900), 4)
        XCTAssertEqual(MacSearchGridLayout.columnCount(availableWidth: 1312), 6)
        XCTAssertEqual(MacSearchGridLayout.columnCount(availableWidth: 100), 1)
        XCTAssertEqual(MacSearchGridLayout.cardColumns.count, 1)
        XCTAssertEqual(MacSearchGridLayout.cardColumns[0].alignment, .top)
        XCTAssertEqual(
            AlbumGridLayout.cardColumns(minimum: 180, maximum: 240, spacing: 24)[0].alignment,
            .top
        )
    }

    // MARK: - resonantWindowSize environment default

    func testWindowSizeEnvironmentDefault() {
        let env = EnvironmentValues()
        XCTAssertEqual(env.resonantWindowSize, CGSize(width: 1440, height: 900))
    }

    // MARK: - unwired environment default

    func testEnvironmentDefaultUnchanged() {
        // The unwired default (pre-M15 Mac behavior) must stay
        // the M13 regular table values, proportional (not arrangement-
        // driven).
        let env = EnvironmentValues()
        let def = env.resonantLayout
        XCTAssertEqual(def, .unwiredDefault)
        XCTAssertFalse(def.arrangementDriven)
        XCTAssertEqual(def.textScale, 1.15, accuracy: 1e-9)
        XCTAssertEqual(def.displayFontScale, 0.92, accuracy: 1e-9)
        XCTAssertEqual(def.windowScale, 1.0, accuracy: 1e-9)
    }
}
