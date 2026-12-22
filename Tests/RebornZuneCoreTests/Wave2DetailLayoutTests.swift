import SwiftUI
import XCTest
@testable import RebornZuneCore

final class Wave2DetailLayoutTests: XCTestCase {
    func testCompactHeaderTokenAndCollapseThreshold() {
        XCTAssertEqual(ResonantDetailLayout.compactHeaderHeight, 56)
        XCTAssertFalse(ResonantDetailLayout.isHeaderCollapsed(headerBottom: 1))
        XCTAssertTrue(ResonantDetailLayout.isHeaderCollapsed(headerBottom: 0))
        XCTAssertTrue(ResonantDetailLayout.isHeaderCollapsed(headerBottom: -40))
    }

    func testMinimumWindowTrackViewportFitsSevenRowsAfterCollapse() {
        let viewportHeight: CGFloat = 448
        XCTAssertEqual(ResonantDetailLayout.fullyVisibleTrackRows(
            viewportHeight: viewportHeight, compactHeaderVisible: true), 7)
    }

    func testResponsiveDisplayTitlesUseTokenStepsAndCJKRules() {
        XCTAssertEqual(ResonantTextStyle.pageTitle(for: CGSize(width: 1280, height: 800)), .display1)
        XCTAssertEqual(ResonantTextStyle.pageTitle(for: CGSize(width: 1279, height: 800)), .display2)
        XCTAssertEqual(ResonantTextStyle.pageTitle(for: CGSize(width: 1000, height: 800)), .display2)
        XCTAssertEqual(ResonantTextStyle.pageTitle(for: CGSize(width: 999, height: 800)), .display3)
        XCTAssertEqual(ResonantTextStyle.pageTitle(for: CGSize(width: 1440, height: 719)), .display2)

        let style = ResonantTextStyle.display1
        XCTAssertEqual(style.transformedText("夜间 Drive"), "夜间 Drive")
        XCTAssertEqual(style.trackingPoints(for: "夜间 Drive"), 0)
        XCTAssertEqual(style.resolvedWeight(for: "夜间 Drive"), .light)
        XCTAssertEqual(style.size, 128)
    }

    func testCompactLibraryStatusUsesScrollableCompactInsets() {
        XCTAssertEqual(ResonantStatusLayout.contentPadding(windowWidth: 900), 32)
        XCTAssertEqual(ResonantStatusLayout.contentPadding(windowWidth: 1440), 80)
        XCTAssertEqual(ResonantStatusLayout.symbolSize(windowWidth: 900), 64)
    }

    func testCompactTwoLineAlbumHeroAlignsActionAndCoverBottoms() {
        XCTAssertTrue(ResonantDetailLayout.alignsHeroActionsWithCoverBottom(
            compact: true, titleLineCount: 2))
        XCTAssertFalse(ResonantDetailLayout.alignsHeroActionsWithCoverBottom(
            compact: true, titleLineCount: 1))
        XCTAssertFalse(ResonantDetailLayout.alignsHeroActionsWithCoverBottom(
            compact: false, titleLineCount: 2))
    }

    func testNewPivotAndCompactTrackGeometryMatchesHomeArtboards() {
        XCTAssertEqual(PivotNavLayout.topPadding(windowWidth: 1440), 48)
        XCTAssertEqual(PivotNavLayout.height(windowWidth: 1440), 104)
        XCTAssertEqual(PivotNavLayout.fontSize(windowWidth: 1440), 40)
        XCTAssertEqual(PivotNavLayout.lineHeight(windowWidth: 1440), 48)
        XCTAssertEqual(PivotNavLayout.gap(windowWidth: 1440), 40)
        XCTAssertEqual(PivotNavLayout.topPadding(windowWidth: 900), 36)
        XCTAssertEqual(PivotNavLayout.height(windowWidth: 900), 80)
        XCTAssertEqual(PivotNavLayout.fontSize(windowWidth: 900), 32)
        XCTAssertEqual(PivotNavLayout.lineHeight(windowWidth: 900), 40)
        XCTAssertEqual(PivotNavLayout.gap(windowWidth: 900), 28)
        XCTAssertEqual(ResonantTrackRow.Variant.album.rowHeight(windowWidth: 900), 56)
        XCTAssertEqual(ResonantTrackRow.Variant.album.rowHeight(windowWidth: 1440), 56)
    }

    func testMinimumAlbumWindowFitsFiveRowsWithExistingTrackAndActionMetrics() {
        let windowSize = CGSize(width: 900, height: 600)
        let singleLineHeaderContentHeight: CGFloat = 58 + 12 + 36

        XCTAssertEqual(AlbumDetailLayout.coverSize(windowSize: windowSize), 112)
        XCTAssertEqual(AlbumDetailLayout.completeTrackRows(
            windowSize: windowSize, titleContentHeight: singleLineHeaderContentHeight), 5)
        XCTAssertEqual(AlbumDetailLayout.trackListTop(
            windowSize: windowSize, titleContentHeight: singleLineHeaderContentHeight), 242)
        for titleContentHeight in [114, 112] as [CGFloat] {
            let firstRowTop = AlbumDetailLayout.trackListTop(
                windowSize: windowSize, titleContentHeight: titleContentHeight)
            XCTAssertLessThanOrEqual(firstRowTop, 248)
            XCTAssertLessThanOrEqual(firstRowTop + 5 * 56, 528)
            XCTAssertEqual(AlbumDetailLayout.completeTrackRows(
                windowSize: windowSize, titleContentHeight: titleContentHeight), 5)
        }
        XCTAssertEqual(ResonantTrackRow.Variant.album.rowHeight(windowWidth: 900), 56)
        XCTAssertEqual(AlbumDetailActionLayout.buttonSize(windowWidth: 900), 36)
    }

    @MainActor
    func testMinimumAlbumLongEnglishAndCJKTitlesKeepTwoLinesWithinHeightBudget() {
        let windowSize = CGSize(width: 900, height: 600)
        let width = AlbumDetailLayout.titleWidth(windowSize: windowSize)
        let english = HomeTitleFitter.split(
            "The Unbearable Lightness of Being Awake at 4 A.M. (Deluxe Edition) [2024 Remaster]")
        let englishLayout = HomeTitleFitter.fitDetail(
            title: english.main.lowercased(), edition: english.edition,
            maxWidth: width, compact: true,
            measure: { HomeTitleTypography.width($0, size: $1, isCJK: $2, light: true) })
        let cjkLayout = HomeTitleFitter.fitDetail(
            title: "潮汐与灯塔之间的漫长夏天和海边来信", edition: nil,
            maxWidth: width, compact: true,
            measure: { HomeTitleTypography.width($0, size: $1, isCJK: $2, light: true) })

        XCTAssertEqual(englishLayout.lines.count, 2)
        XCTAssertEqual(CGFloat(englishLayout.lines.count) * englishLayout.lineHeight + 28, 114)
        XCTAssertEqual(cjkLayout.lines.count, 2)
        XCTAssertLessThanOrEqual(CGFloat(cjkLayout.lines.count) * cjkLayout.lineHeight, 112)
    }

    func testMosaicCellsCanFillTheirTwoCoverRectsWithoutAspectRatioOverflow() {
        XCTAssertEqual(CoverArtLayout.contentSize(
            in: CGSize(width: 100, height: 200), preservesSquareAspectRatio: false),
            CGSize(width: 100, height: 200))
        XCTAssertEqual(CoverArtLayout.contentSize(
            in: CGSize(width: 100, height: 200), preservesSquareAspectRatio: true),
            CGSize(width: 100, height: 100))
    }
}
