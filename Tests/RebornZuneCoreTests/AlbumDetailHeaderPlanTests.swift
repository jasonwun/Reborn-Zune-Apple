import AppKit
import SwiftUI
import XCTest
@testable import RebornZuneCore

@MainActor
final class AlbumDetailHeaderPlanTests: XCTestCase {
    private func titleMeasure(_ text: String, _ size: CGFloat, _ isCJK: Bool) -> CGFloat {
        HomeTitleTypography.width(text, size: size, isCJK: isCJK, light: true)
    }

    private func uiMeasure(_ text: String, _ size: CGFloat) -> CGFloat {
        let font = NSFont(name: "BarlowCondensed-Regular", size: size)
            ?? .systemFont(ofSize: size)
        return NSAttributedString(string: text, attributes: [.font: font]).size().width
    }

    private func plan(
        title: String,
        artist: String = "Wayne Holloway",
        size: CGSize,
        hasPlaylistActions: Bool = true
    ) -> AlbumHeaderPlan {
        AlbumDetailLayout.headerPlan(
            title: title, artist: artist, hasPlaylistActions: hasPlaylistActions,
            windowSize: size, measureTitle: titleMeasure, measureUI: uiMeasure)
    }

    private func multiDiscAlbum() -> Album {
        let tracks = (0..<8).map { index in
            Music(
                id: "track-\(index)", url: URL(fileURLWithPath: "/tmp/\(index).m4a"),
                title: "Track \(index)", artist: "Artist", albumArtist: "Artist",
                albumTitle: "Album", year: nil,
                trackNumber: index < 2 ? index + 1 : index - 1,
                discNumber: index < 2 ? 1 : 2,
                duration: 60, artworkData: nil)
        }
        return Album(id: "album", title: "Album", albumArtist: "Artist", year: 2024, tracks: tracks)
    }

    func testNavigationIsFixedByWidthWithoutAlbumOverrides() {
        for width: CGFloat in [999, 1000] {
            let narrow = width < 1000
            XCTAssertEqual(PivotNavLayout.topPadding(windowWidth: width), narrow ? 36 : 48)
            XCTAssertEqual(PivotNavLayout.height(windowWidth: width), narrow ? 80 : 104)
            let size = CGSize(width: width, height: 600)
            XCTAssertEqual(AlbumDetailLayout.backLinkTop(windowSize: size), narrow ? 92 : 120)
            XCTAssertEqual(AlbumDetailLayout.backBottom(windowSize: size), narrow ? 120 : 148)
            XCTAssertEqual(
                PivotNavLayout.height(windowWidth: width) + (narrow ? 40 : 44),
                AlbumDetailLayout.backBottom(windowSize: size))
        }
    }

    func testCompactDefinitionIsWidthBelow1000OrHeightBelow800() {
        XCTAssertTrue(AlbumDetailLayout.isCompact(windowSize: CGSize(width: 999, height: 900)))
        XCTAssertFalse(AlbumDetailLayout.isCompact(windowSize: CGSize(width: 1000, height: 800)))
        XCTAssertTrue(AlbumDetailLayout.isCompact(windowSize: CGSize(width: 1000, height: 799)))
        XCTAssertTrue(AlbumDetailLayout.isCompact(windowSize: CGSize(width: 1440, height: 700)))
    }

    func testExact900And1000By600Geometry() {
        let p900 = plan(title: "Long Island City", size: CGSize(width: 900, height: 600))
        XCTAssertTrue(p900.isCompact)
        XCTAssertEqual(p900.backBottom, 120)
        XCTAssertEqual(p900.budget, 128)
        XCTAssertEqual(p900.coverSize, 128)
        XCTAssertEqual(p900.headerHeight, p900.budget)
        XCTAssertLessThanOrEqual(p900.headerHeight, p900.budget)
        XCTAssertEqual(p900.coverFrame.origin.x, 32, accuracy: 0.001)
        XCTAssertEqual(p900.coverFrame.origin.y, 120, accuracy: 0.001)
        XCTAssertEqual(p900.coverFrame.width, 128, accuracy: 0.001)
        XCTAssertEqual(p900.rightColumnX, 184, accuracy: 0.001)
        XCTAssertEqual(p900.actionHeight, 36)
        XCTAssertEqual(p900.actionRowTop, 212, accuracy: 0.001)
        XCTAssertEqual(p900.actionRowBottom, 248, accuracy: 0.001)
        XCTAssertEqual(p900.firstRowTop, 248, accuracy: 0.001)
        XCTAssertEqual(p900.fifthRowBottom, 528, accuracy: 0.001)
        XCTAssertEqual(p900.windowSize.height - 72, 528, accuracy: 0.001)

        let p1000 = plan(title: "Long Island City", size: CGSize(width: 1000, height: 600))
        XCTAssertTrue(p1000.isCompact)
        XCTAssertEqual(p1000.backBottom, 148)
        XCTAssertEqual(p1000.budget, 100)
        XCTAssertEqual(p1000.coverSize, 100)
        XCTAssertEqual(p1000.coverFrame.origin.y, 148, accuracy: 0.001)
        XCTAssertEqual(p1000.headerHeight, p1000.budget)
        XCTAssertEqual(p1000.fifthRowBottom, 528, accuracy: 0.001)
    }

    func testHeightAndWidthThresholdsOnBothSides() {
        // Narrow width: B = H - 472. Cover 144 at B=144 -> H=616.
        XCTAssertEqual(plan(title: "4", size: CGSize(width: 900, height: 615)).coverSize, 143)
        XCTAssertEqual(plan(title: "4", size: CGSize(width: 900, height: 616)).coverSize, 144)
        // Narrow B = 168 at H = 640.
        XCTAssertEqual(plan(title: "4", size: CGSize(width: 900, height: 639)).budget, 167)
        XCTAssertEqual(plan(title: "4", size: CGSize(width: 900, height: 640)).budget, 168)
        // Width 1000 (T=148): B = H - 500. Cover 144 at H = 644, B = 168 at H = 668.
        XCTAssertEqual(plan(title: "4", size: CGSize(width: 1000, height: 643)).coverSize, 143)
        XCTAssertEqual(plan(title: "4", size: CGSize(width: 1000, height: 644)).coverSize, 144)
        XCTAssertEqual(plan(title: "4", size: CGSize(width: 1000, height: 667)).budget, 167)
        XCTAssertEqual(plan(title: "4", size: CGSize(width: 1000, height: 668)).budget, 168)

        let w999 = plan(title: "Long Island City", size: CGSize(width: 999, height: 600))
        let w1000 = plan(title: "Long Island City", size: CGSize(width: 1000, height: 600))
        XCTAssertEqual(w999.backBottom, 120)
        XCTAssertEqual(w1000.backBottom, 148)
        XCTAssertEqual(w999.coverFrame.origin.x, 32)
        XCTAssertEqual(w1000.coverFrame.origin.x, 40)

        let wideNonCompact = plan(title: "Low Tide Atlas", size: CGSize(width: 1000, height: 800))
        XCTAssertFalse(wideNonCompact.isCompact)
        XCTAssertEqual(wideNonCompact.coverSize, 288)
        XCTAssertTrue(wideNonCompact.showsMetadata)
        XCTAssertEqual(wideNonCompact.titleLayout.fontSize, 132)
        XCTAssertEqual(wideNonCompact.editionFontSize, 24)
        XCTAssertEqual(wideNonCompact.editionLineHeight, 32)
        XCTAssertEqual(wideNonCompact.editionTopGap, 12)
    }

    func testTwoLineWithoutEditionUses44LatinAnd36CJKAt900x600() {
        let english = plan(
            title: "The Lighthouse At Midnight On A Harbourless Coast",
            size: CGSize(width: 900, height: 600))
        XCTAssertEqual(english.titleLayout.lines.count, 2)
        XCTAssertEqual(english.titleLayout.fontSize, 44)
        XCTAssertEqual(english.titleLayout.lineHeight, 40)
        XCTAssertLessThanOrEqual(
            CGFloat(english.titleLayout.lines.count) * english.titleLayout.lineHeight
                + 12 + english.actionHeight,
            english.budget)
        XCTAssertTrue(english.combinesArtistAndActions)
        XCTAssertFalse(english.showsMetadata)
        XCTAssertEqual(english.actionHeight, 36)

        let cjk = plan(title: "潮汐与灯塔之间的漫长夏天和海边来信", size: CGSize(width: 900, height: 600))
        XCTAssertEqual(cjk.titleLayout.lines.count, 2)
        XCTAssertEqual(cjk.titleLayout.fontSize, 36)
        XCTAssertEqual(cjk.titleLayout.lineHeight, 39)
        XCTAssertLessThanOrEqual(
            CGFloat(cjk.titleLayout.lines.count) * cjk.titleLayout.lineHeight
                + 12 + cjk.actionHeight,
            cjk.budget)
        XCTAssertTrue(cjk.combinesArtistAndActions)
        XCTAssertFalse(cjk.showsMetadata)
    }

    func testExtremelyShortWindowAdaptsTitleToBudgetMinus48() {
        for size in [CGSize(width: 900, height: 600), CGSize(width: 1000, height: 600)] {
            let latin = plan(
                title: "The Lighthouse At Midnight On A Harbourless Coast", size: size)
            let cjk = plan(title: "潮汐与灯塔之间的漫长夏天和海边来信", size: size)
            for p in [latin, cjk] {
                XCTAssertLessThanOrEqual(
                    CGFloat(p.titleLayout.lines.count) * p.titleLayout.lineHeight,
                    p.budget - 48)
                XCTAssertLessThanOrEqual(p.headerHeight, p.budget)
                XCTAssertLessThanOrEqual(p.fifthRowBottom, size.height - 72)
            }
        }
    }

    func testSingleLineFirstDropsStatsThenCombinesArtistAndActions() {
        let shortWindow = plan(title: "Long Island City", size: CGSize(width: 900, height: 600))
        XCTAssertEqual(shortWindow.titleLayout.lines.count, 1)
        XCTAssertFalse(shortWindow.showsMetadata)
        XCTAssertTrue(shortWindow.combinesArtistAndActions)
        XCTAssertEqual(shortWindow.titleLayout.fontSize, 64)
        XCTAssertLessThanOrEqual(shortWindow.actionHeight, 36)

        let tallerCompact = plan(title: "Long Island City", size: CGSize(width: 900, height: 640))
        XCTAssertEqual(tallerCompact.titleLayout.lines.count, 1)
        XCTAssertTrue(tallerCompact.showsMetadata)
        XCTAssertFalse(tallerCompact.combinesArtistAndActions)
        XCTAssertLessThanOrEqual(tallerCompact.headerHeight, tallerCompact.budget)
    }

    func testEditionStandaloneRequiredAtBudget168AndAboveNeverInline() {
        let title = "The Unbearable Lightness of Being Awake at 4 A.M. (Deluxe Edition)"
        for size in [CGSize(width: 900, height: 640), CGSize(width: 1000, height: 668)] {
            let p = plan(title: title, artist: "Aoki", size: size)
            XCTAssertGreaterThanOrEqual(p.budget, 168)
            XCTAssertEqual(p.editionPlacement, .standalone)
            XCTAssertNotNil(p.titleLayout.edition)
            XCTAssertNil(p.inlineEdition)
            XCTAssertEqual(p.titleLayout.fontSize, 48)
            XCTAssertEqual(p.editionFontSize, 20)
            XCTAssertEqual(p.editionLineHeight, 24)
            XCTAssertEqual(p.editionTopGap, 8)
            XCTAssertEqual(p.coverSize, 144)
            XCTAssertEqual(p.coverFrame.maxY, p.firstRowTop, accuracy: 0.001)
            XCTAssertLessThanOrEqual(p.headerHeight, p.budget)

            let cjk = plan(title: "潮汐与灯塔之间的漫长夏天和海边来信（现场录音）", artist: "青木", size: size)
            XCTAssertEqual(cjk.titleLayout.lines.count, 2)
            XCTAssertEqual(cjk.titleLayout.fontSize, 40)
            XCTAssertEqual(cjk.editionPlacement, .standalone)
        }
    }

    func testEditionInlineAllowedOnlyBelowBudget168AndTwoLines() {
        let title = "The Unbearable Lightness of Being Awake at 4 A.M. (Remaster)"
        // B = 150 (narrow H = 622), short artist so inline fits horizontally.
        let below = plan(title: title, artist: "Aoki", size: CGSize(width: 900, height: 622))
        XCTAssertEqual(below.budget, 150)
        XCTAssertEqual(below.editionPlacement, .inline)
        XCTAssertEqual(below.inlineEdition, "remaster")
        XCTAssertNil(below.titleLayout.edition)
        XCTAssertTrue(below.combinesArtistAndActions)
        XCTAssertFalse(below.showsMetadata)
        XCTAssertEqual(below.titleLayout.fontSize, 48)
        XCTAssertLessThanOrEqual(
            CGFloat(below.titleLayout.lines.count) * below.titleLayout.lineHeight
                + 12 + below.actionHeight,
            below.budget)

        // At B >= 168 the same content must use the standalone subtitle instead of inline.
        let at168 = plan(title: title, artist: "Aoki", size: CGSize(width: 900, height: 640))
        XCTAssertEqual(at168.budget, 168)
        XCTAssertEqual(at168.editionPlacement, .standalone)
        XCTAssertNil(at168.inlineEdition)
    }

    func testEditionDroppedAsWholeFieldWithoutOrphanSeparatorKeepsFullTextForHelpAndAX() {
        let fullTitle = "The Unbearable Lightness of Being Awake at 4 A.M. (Deluxe Edition) [2024 Remaster]"
        let split = HomeTitleFitter.split(fullTitle)
        let p = plan(
            title: fullTitle,
            artist: "Marisol Vega & The Night Shift Orchestra",
            size: CGSize(width: 900, height: 600))
        XCTAssertEqual(p.budget, 128)
        XCTAssertEqual(p.editionPlacement, .omitted)
        XCTAssertNil(p.inlineEdition)
        XCTAssertNil(p.titleLayout.edition)
        XCTAssertFalse(p.showsMetadata)
        XCTAssertEqual(p.titleLayout.fontSize, 44)
        XCTAssertEqual(p.fullEdition, split.edition)
        XCTAssertTrue(p.accessibilityTitle.contains("Deluxe Edition"))
        XCTAssertTrue(p.accessibilityTitle.contains("2024 Remaster"))
        XCTAssertEqual(p.accessibilityTitle, fullTitle)
        XCTAssertTrue(p.inlineEdition?.isEmpty ?? true)
    }

    func testSingleLineWithEditionKeepsSubtitleWhenItFitsElseFallsBack() {
        let title = "Night Drive (Live)"
        let fits = plan(title: title, size: CGSize(width: 900, height: 616))
        XCTAssertEqual(fits.titleLayout.lines.count, 1)
        XCTAssertEqual(fits.budget, 144)
        XCTAssertEqual(fits.editionPlacement, .standalone)
        XCTAssertEqual(fits.editionFontSize, 20)
        XCTAssertEqual(fits.editionTopGap, 8)

        let fallback = plan(title: title, size: CGSize(width: 900, height: 600))
        XCTAssertEqual(fallback.titleLayout.lines.count, 1)
        XCTAssertEqual(fallback.editionPlacement, .omitted)
        XCTAssertNil(fallback.titleLayout.edition)
        XCTAssertTrue(fallback.accessibilityTitle.contains("Live"))
    }

    func testEditionOmittedWhenFullFieldTooWideInsteadOfTruncating() {
        let longEditionTitle = "Night Drive (A Very Long Extended Deluxe Anniversary Super Deluxe Edition Subtitle That Cannot Fit)"
        let p = plan(title: longEditionTitle, size: CGSize(width: 900, height: 616))
        if p.editionPlacement == .standalone || p.editionPlacement == .inline {
            let shown = p.inlineEdition ?? p.titleLayout.edition ?? ""
            XCTAssertLessThanOrEqual(uiMeasure(shown, 20), p.titleWidth + 0.001)
            XCTAssertFalse(shown.contains("…"))
        } else {
            XCTAssertEqual(p.editionPlacement, .omitted)
            XCTAssertFalse(p.accessibilityTitle.contains("…"))
        }
    }

    func testMultiDiscFiveCompleteSongsAcrossAllRequiredBoundaries() {
        let album = multiDiscAlbum()
        let rows = album.trackPresentation
        XCTAssertEqual(rows.prefix(5).count, 5)
        XCTAssertEqual(rows[2].discHeading, "Disc 2")
        let sizes: [CGSize] = [
            CGSize(width: 999, height: 600), CGSize(width: 1000, height: 600),
            CGSize(width: 999, height: 616), CGSize(width: 1000, height: 616),
            CGSize(width: 999, height: 640), CGSize(width: 1000, height: 640),
            CGSize(width: 999, height: 644), CGSize(width: 1000, height: 644),
            CGSize(width: 999, height: 668), CGSize(width: 1000, height: 668),
            CGSize(width: 999, height: 800), CGSize(width: 1000, height: 800),
        ]
        for size in sizes {
            let p = plan(title: album.title, size: size)
            XCTAssertEqual(AlbumDetailLayout.inlineDiscNumber(for: rows[0], windowSize: size), size.height < 800 || size.width < 1000 ? 1 : nil)
            if p.isCompact {
                XCTAssertFalse(AlbumDetailLayout.showsStandaloneDiscHeading(windowSize: size))
                XCTAssertNotNil(AlbumDetailLayout.inlineDiscNumber(for: rows[2], windowSize: size))
                XCTAssertEqual(p.firstRowTop, size.height - 352, accuracy: 0.001)
                XCTAssertEqual(p.fifthRowBottom, size.height - 72, accuracy: 0.001)
                XCTAssertLessThanOrEqual(p.headerHeight, p.budget)
            } else {
                XCTAssertTrue(AlbumDetailLayout.showsStandaloneDiscHeading(windowSize: size))
                XCTAssertNil(AlbumDetailLayout.inlineDiscNumber(for: rows[2], windowSize: size))
            }
        }
    }

    func testPlanDrivesActionHeightWidthAndFontAcrossCompactAndWideBoundaries() {
        for size in [
            CGSize(width: 1279, height: 799), CGSize(width: 1280, height: 799),
            CGSize(width: 1440, height: 700), CGSize(width: 1440, height: 799),
            CGSize(width: 999, height: 799), CGSize(width: 1000, height: 799),
        ] {
            let p = plan(title: "Long Island City", size: size)
            XCTAssertTrue(p.isCompact, "expected compact at \(size)")
            XCTAssertEqual(p.actionHeight, 36, "compact action height at \(size)")
            let expectedFont: CGFloat = size.width >= 1280 ? 21 : 19
            XCTAssertEqual(p.playlistButtonWidth, 100, "compact playlist width at \(size)")
            XCTAssertEqual(p.secondaryFontSize, expectedFont, "width-based secondary font at \(size)")
            XCTAssertEqual(p.coverFrame.maxY, p.firstRowTop, accuracy: 0.001)
            XCTAssertEqual(p.firstRowTop, size.height - 352, accuracy: 0.001)
            XCTAssertEqual(p.fifthRowBottom, size.height - 72, accuracy: 0.001)
            let titleBlock = CGFloat(p.titleLayout.lines.count) * p.titleLayout.lineHeight
                + (p.editionPlacement == .standalone ? p.editionTopGap + p.editionLineHeight : 0)
            if p.combinesArtistAndActions {
                XCTAssertLessThanOrEqual(titleBlock + 12 + p.actionHeight, p.budget + 0.001)
            }
            XCTAssertLessThanOrEqual(p.actionRowTop, p.actionRowBottom)
            XCTAssertEqual(p.actionRowBottom, p.firstRowTop, accuracy: 0.001)
        }

        let belowWide = plan(title: "Long Island City", size: CGSize(width: 1279, height: 800))
        XCTAssertFalse(belowWide.isCompact)
        XCTAssertEqual(belowWide.actionHeight, 36)
        XCTAssertEqual(belowWide.playlistButtonWidth, 100)
        XCTAssertEqual(belowWide.secondaryFontSize, 19)

        for size in [CGSize(width: 1280, height: 800), CGSize(width: 1440, height: 900)] {
            let wide = plan(title: "Long Island City", size: size)
            XCTAssertFalse(wide.isCompact)
            XCTAssertEqual(wide.actionHeight, 44)
            XCTAssertEqual(wide.playlistButtonWidth, 110)
            XCTAssertEqual(wide.secondaryFontSize, 21)
        }
    }

    func testActionRowWidthMeasuresSecondaryLabelsAtRenderedFontSize() {
        for windowSize in [
            CGSize(width: 1440, height: 700), CGSize(width: 1280, height: 799),
            CGSize(width: 1279, height: 800), CGSize(width: 1440, height: 800),
            CGSize(width: 1100, height: 700),
        ] {
            var measured: [String: CGFloat] = [:]
            _ = AlbumDetailLayout.actionRowWidth(
                windowSize: windowSize, hasPlaylistActions: true
            ) { text, size in
                measured[text] = size
                return 50
            }
            let expectedSecondary: CGFloat = windowSize.width >= 1280 ? 21 : 19
            let expectedHeight: CGFloat = windowSize.width >= 1280 && windowSize.height >= 800 ? 44 : 36
            XCTAssertEqual(measured["shuffle"], expectedSecondary, "shuffle font size at \(windowSize)")
            XCTAssertEqual(measured["add to queue"], expectedSecondary, "queue font size at \(windowSize)")
            XCTAssertEqual(measured["play album"], expectedHeight == 36 ? 17 : 18)
        }
    }

    func testEditionAccessibilityFullTextPreservesOriginalMixedCase() {
        let mixed = "Night Signal (Live At Red Rocks) [Remastered 2024]"
        let expectedFullEdition = "Live At Red Rocks · Remastered 2024"

        for size in [CGSize(width: 900, height: 640), CGSize(width: 1440, height: 900)] {
            let p = plan(title: mixed, artist: "Aoki", size: size)
            XCTAssertEqual(p.editionPlacement, .standalone)
            XCTAssertEqual(p.standaloneEditionFullText, expectedFullEdition)
            XCTAssertEqual(
                p.titleLayout.edition.map { p.titleLayout.isCJK ? $0 : $0.lowercased() },
                "live at red rocks · remastered 2024")
            XCTAssertNil(p.inlineEditionFullText)
            XCTAssertEqual(p.accessibilityTitle, mixed)
        }

        let inline = plan(
            title: "The Unbearable Lightness of Being Awake at 4 A.M. (Live Mix)",
            artist: "Aoki", size: CGSize(width: 900, height: 622))
        XCTAssertEqual(inline.budget, 150)
        XCTAssertEqual(inline.editionPlacement, .inline)
        XCTAssertEqual(inline.inlineEdition, "live mix")
        XCTAssertEqual(inline.inlineEditionFullText, "Live Mix")
        XCTAssertNil(inline.standaloneEditionFullText)
        XCTAssertEqual(inline.accessibilityTitle, "The Unbearable Lightness of Being Awake at 4 A.M. (Live Mix)")

        let omitted = plan(
            title: mixed, artist: "Marisol Vega & The Night Shift Orchestra",
            size: CGSize(width: 900, height: 600))
        XCTAssertEqual(omitted.editionPlacement, .omitted)
        XCTAssertNil(omitted.standaloneEditionFullText)
        XCTAssertNil(omitted.inlineEditionFullText)
        XCTAssertEqual(omitted.accessibilityTitle, mixed)
        XCTAssertTrue(omitted.accessibilityTitle.contains("Live At Red Rocks"))
        XCTAssertTrue(omitted.accessibilityTitle.contains("Remastered 2024"))
    }

    func testWideOtherLayoutsAndActionCopyAreUnchanged() {
        let wide = plan(
            title: "The Unbearable Lightness of Being Awake at 4 A.M. (Deluxe Edition)",
            size: CGSize(width: 1440, height: 900))
        XCTAssertFalse(wide.isCompact)
        XCTAssertEqual(wide.coverSize, 288)
        XCTAssertEqual(wide.titleLayout.fontSize, 80)
        XCTAssertEqual(wide.titleLayout.lines.count, 2)
        XCTAssertTrue(wide.showsMetadata)
        XCTAssertFalse(wide.combinesArtistAndActions)
        XCTAssertEqual(wide.actionHeight, 44)
        XCTAssertEqual(AlbumDetailActionLayout.secondaryFontSize(windowWidth: 1440), 21)
        XCTAssertEqual(AlbumDetailActionLayout.secondaryFontSize(windowWidth: 900), 19)
        XCTAssertEqual(CollectionTrackRowLayout.albumTitleSize, 24)
        XCTAssertEqual(ResonantTrackRow.Variant.album.rowHeight(windowWidth: 900), 56)
        XCTAssertEqual(CollectionTrackRowLayout.optionsWidth, 84)
    }
}
