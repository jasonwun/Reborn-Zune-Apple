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

    func testMinimumAlbumWindowUsesActualMetricsForFiveCompleteRows() {
        let windowSize = CGSize(width: 900, height: 600)
        let singleLineHeaderContentHeight: CGFloat = 58 + 12 + 28 + 36

        XCTAssertEqual(AlbumDetailLayout.coverSize(windowSize: windowSize), 144)
        XCTAssertEqual(AlbumDetailLayout.pivotTopPadding(windowSize: windowSize), 28)
        XCTAssertEqual(AlbumDetailLayout.pivotHeight(windowSize: windowSize), 72)
        XCTAssertEqual(AlbumDetailLayout.backTopPadding(windowSize: windowSize), 4)
        XCTAssertEqual(AlbumDetailLayout.backHeight(windowSize: windowSize), 32)
        XCTAssertEqual(AlbumDetailLayout.spaceBeforeHeader(windowSize: windowSize), 0)
        XCTAssertEqual(AlbumDetailLayout.spaceAfterHeader(windowSize: windowSize), 0)
        XCTAssertEqual(AlbumDetailLayout.metadataBottomPadding(windowSize: windowSize), 0)
        for titleContentHeight in [singleLineHeaderContentHeight, 114, 112] as [CGFloat] {
            let firstRowTop = AlbumDetailLayout.pivotHeight(windowSize: windowSize)
                + AlbumDetailLayout.backHeight(windowSize: windowSize)
                + max(AlbumDetailLayout.coverSize(windowSize: windowSize), titleContentHeight)
                + AlbumDetailLayout.spaceBeforeHeader(windowSize: windowSize)
                + AlbumDetailLayout.spaceAfterHeader(windowSize: windowSize)
            XCTAssertEqual(firstRowTop, 248)
            XCTAssertEqual(firstRowTop + 5 * 56, 528)
        }
        XCTAssertLessThanOrEqual(singleLineHeaderContentHeight, 144)
        XCTAssertEqual(ResonantTrackRow.Variant.album.rowHeight(windowWidth: 900), 56)
        XCTAssertEqual(AlbumDetailActionLayout.buttonSize(windowWidth: 900), 36)
    }

    @MainActor
    func testMinimumAlbumLongEnglishAndCJKTitlesKeepTwoLinesWithinHeightBudget() {
        let windowSize = CGSize(width: 900, height: 600)
        let width = AlbumDetailLayout.titleWidth(windowSize: windowSize)
        let singleLine = HomeTitleFitter.fitDetail(
            title: "long island city", edition: nil,
            maxWidth: AlbumDetailLayout.titleWidth(windowSize: windowSize), compact: true,
            measure: { HomeTitleTypography.width($0, size: $1, isCJK: $2, light: true) })
        XCTAssertEqual(singleLine.lines.count, 1)
        XCTAssertEqual(AlbumDetailLayout.coverSize(windowSize: windowSize), 144)
        let english = HomeTitleFitter.split(
            "The Unbearable Lightness of Being Awake at 4 A.M. (Deluxe Edition) [2024 Remaster]")
        let englishLayout = HomeTitleFitter.fitDetail(
            title: english.main.lowercased(), edition: english.edition,
            maxWidth: width, compact: true, heightSafeTwoLines: true,
            measure: { HomeTitleTypography.width($0, size: $1, isCJK: $2, light: true) })
        let cjkLayout = HomeTitleFitter.fitDetail(
            title: "潮汐与灯塔之间的漫长夏天和海边来信", edition: nil,
            maxWidth: width, compact: true, heightSafeTwoLines: true,
            measure: { HomeTitleTypography.width($0, size: $1, isCJK: $2, light: true) })

        XCTAssertEqual(englishLayout.lines.count, 2)
        XCTAssertEqual(englishLayout.fontSize, 48)
        XCTAssertEqual(CGFloat(englishLayout.lines.count) * englishLayout.lineHeight + 8 + 36, 130)
        XCTAssertEqual(cjkLayout.lines.count, 2)
        XCTAssertEqual(cjkLayout.fontSize, 40)
        XCTAssertLessThanOrEqual(CGFloat(cjkLayout.lines.count) * cjkLayout.lineHeight + 12 + 36, 144)
    }

    func testMinimumAlbumMultiDiscKeepsFiveSongRowsWithInlineDiscBoundaries() {
        let tracks = (0..<6).map { index in
            Music(
                id: "track-\(index)", url: URL(fileURLWithPath: "/tmp/\(index).m4a"),
                title: "Track \(index)", artist: "Artist", albumArtist: "Artist",
                albumTitle: "Album", year: nil,
                trackNumber: index < 2 ? index + 1 : index - 1,
                discNumber: index < 2 ? 1 : 2,
                duration: 60, artworkData: nil)
        }
        let album = Album(id: "album", title: "Album", albumArtist: "Artist", year: nil, tracks: tracks)
        let rows = album.trackPresentation
        let compact = CGSize(width: 900, height: 600)

        XCTAssertFalse(AlbumDetailLayout.showsStandaloneDiscHeading(windowSize: compact))
        XCTAssertTrue(AlbumDetailLayout.showsStandaloneDiscHeading(
            windowSize: CGSize(width: 1440, height: 900)))
        XCTAssertEqual(rows.prefix(5).map(\.track.id), ["track-0", "track-1", "track-2", "track-3", "track-4"])
        XCTAssertEqual(rows[0].discHeading, "Disc 1")
        XCTAssertEqual(rows[2].discHeading, "Disc 2")
        XCTAssertEqual(AlbumDetailLayout.inlineDiscNumber(for: rows[0], windowSize: compact), 1)
        XCTAssertEqual(AlbumDetailLayout.inlineDiscNumber(for: rows[2], windowSize: compact), 2)
        XCTAssertNil(AlbumDetailLayout.inlineDiscNumber(for: rows[1], windowSize: compact))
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
