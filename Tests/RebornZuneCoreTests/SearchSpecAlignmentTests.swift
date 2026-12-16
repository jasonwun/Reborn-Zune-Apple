import AppKit
import XCTest
@testable import RebornZuneCore

final class SearchSpecAlignmentTests: XCTestCase {
    func testWideSearchResultsUseTwoColumnsAndCompactResultsStack() {
        XCTAssertEqual(MacSearchResultsLayout.columnCount(windowWidth: 1280), 2)
        XCTAssertEqual(MacSearchResultsLayout.columnCount(windowWidth: 1279), 1)
        XCTAssertEqual(
            MacSearchResultsLayout.keyboardGroupOrder,
            [.songs, .albums, .artists]
        )
        XCTAssertEqual(MacSearchResultsLayout.overviewAlbumColumnCount, 3)
        XCTAssertEqual(MacSearchResultsLayout.overviewSongLimit, 5)
        XCTAssertEqual(MacSearchResultsLayout.compactArtistCoverSize, 44)
        XCTAssertEqual(MacSearchResultsLayout.overviewArtistGap, 24)
        XCTAssertEqual(MacSearchResultsLayout.columnGap, 48)
        XCTAssertEqual(MacSearchHeaderPolicy.emptyGenreTopSpacing, 28)

        let columns = MacSearchResultsLayout.columnWidths(windowWidth: 1440)
        XCTAssertEqual(columns.count, 2)
        XCTAssertEqual(columns.reduce(0, +) + 48, 1328, accuracy: 0.000_001)
        XCTAssertTrue(columns.allSatisfy { $0 > 0 })
    }

    func testSearchFilterTitlesAndResultCountUseCompleteResults() {
        let results = LibrarySearchResults(
            songs: (0..<14).map { Self.snapshot(title: "Song \($0)") },
            artists: (0..<4).map {
                LibrarySearchArtist(id: "artist-\($0)", name: "Artist \($0)", albumCount: 1, genre: nil)
            },
            albums: (0..<5).map {
                LibrarySearchAlbum(id: "album-\($0)", title: "Album \($0)", albumArtist: "Artist", year: 2024, genre: nil)
            }
        )

        XCTAssertEqual(MacSearchPresentation.resultCount(results), 23)
        XCTAssertEqual(MacSearchPresentation.resultCountTitle(results), "23 RESULTS")
        XCTAssertEqual(MacSearchPresentation.filterTitle(for: .grouped, results: results), "All")
        XCTAssertEqual(MacSearchPresentation.filterTitle(for: .songs, results: results), "Songs · 14")
        XCTAssertEqual(MacSearchPresentation.filterTitle(for: .albums, results: results), "Albums · 5")
        XCTAssertEqual(MacSearchPresentation.filterTitle(for: .artists, results: results), "Artists · 4")
        XCTAssertEqual(MacSearchPresentation.clearHint, "ESC CLEAR")
    }

    func testGenreTileCarriesStripeCoverAndAlbumMetadata() {
        let artworkID = UUID()
        let genre = LibrarySearchGenre(name: "Jazz", count: 64, albumCount: 6, artworkTrackID: artworkID)

        XCTAssertEqual(GenreTilePresentation.stripeWidth, 3)
        XCTAssertEqual(GenreTilePresentation.coverSize, 64)
        XCTAssertEqual(GenreTilePresentation.countTitle(genre), "64 TRACKS · 6 ALBUMS")
        XCTAssertEqual(genre.artworkTrackID, artworkID)
        XCTAssertNotNil(GenreTilePresentation.stripeColor(genre: genre, artwork: nil))
    }

    func testCompactGenreGridUsesFourColumnsAndReadableBottomInset() {
        XCTAssertEqual(MacGenreResultsLayout.columnCount(windowWidth: 900), 4)
        XCTAssertEqual(MacGenreResultsLayout.cardWidth(windowWidth: 900), 191, accuracy: 0.000_001)
        XCTAssertEqual(MacGenreResultsLayout.gutter(windowWidth: 900), 32)
        XCTAssertEqual(MacGenreResultsLayout.scrollBottomInset, 24)
        XCTAssertGreaterThanOrEqual(MacGenreResultsLayout.cardWidth(windowWidth: 900), 180)
        XCTAssertLessThanOrEqual(MacGenreResultsLayout.cardWidth(windowWidth: 900), 240)
    }

    func testSearchSelectionCollapsesOnlyOnFocusTransitionAndKeepsVisibleTint() {
        XCTAssertTrue(MacSearchSelectionPolicy.shouldCollapseAutomaticSelection(from: false, to: true))
        XCTAssertFalse(MacSearchSelectionPolicy.shouldCollapseAutomaticSelection(from: true, to: true))
        XCTAssertFalse(MacSearchSelectionPolicy.shouldCollapseAutomaticSelection(from: false, to: false))
        XCTAssertFalse(MacSearchSelectionPolicy.shouldCollapseAutomaticSelection(from: true, to: false))

        let tint = MacSearchSelectionPolicy.selectionBackgroundColor
        XCTAssertNotEqual(tint, NSColor.clear)
        XCTAssertEqual(tint.alphaComponent, 1, accuracy: 0.000_001)
    }

    func testSongSelectionDoesNotKeepQueryActiveAfterFocusLeaves() {
        let songID = UUID()

        XCTAssertTrue(MacSearchSelectionPolicy.queryFieldIsActive(isFieldFocused: true, selectedSongID: nil))
        XCTAssertTrue(MacSearchSelectionPolicy.queryFieldIsActive(isFieldFocused: true, selectedSongID: songID))
        XCTAssertFalse(MacSearchSelectionPolicy.queryFieldIsActive(isFieldFocused: false, selectedSongID: songID))
        XCTAssertFalse(MacSearchSelectionPolicy.queryFieldIsActive(isFieldFocused: false, selectedSongID: nil))
        XCTAssertEqual(MacSearchSelectionPolicy.queryUnderlineHeight(isFieldFocused: true, selectedSongID: songID), 2)
        XCTAssertEqual(MacSearchSelectionPolicy.queryUnderlineHeight(isFieldFocused: false, selectedSongID: songID), 1)
    }

    @MainActor
    func testMovingFocusAwayWithSelectedSongDoesNotRestoreFirstResponder() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 100),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        defer { window.orderOut(nil) }
        let container = NSView(frame: window.contentView?.bounds ?? .zero)
        let textView = ResonantSearchTextView()
        let otherControl = NSView()
        container.addSubview(textView)
        container.addSubview(otherControl)
        window.contentView = container
        window.orderFrontRegardless()
        window.makeKey()
        window.makeFirstResponder(textView)
        window.makeFirstResponder(otherControl)
        XCTAssertTrue(window.firstResponder === otherControl)

        MacSearchNativeTextField.synchronizeFirstResponder(
            of: textView,
            text: "tide",
            isActive: MacSearchSelectionPolicy.queryFieldIsActive(
                isFieldFocused: false,
                selectedSongID: UUID()
            ),
            wasActive: true,
            shouldCollapseSelection: false
        )

        XCTAssertTrue(window.firstResponder === otherControl)
    }

    func testGenreTileUsesLowercaseTitleAndVisibleHoverSurface() {
        let genre = LibrarySearchGenre(name: "Jazz 世界", count: 1)

        XCTAssertEqual(GenreTilePresentation.title(genre), "jazz 世界")
        XCTAssertEqual(GenreTilePresentation.background(hovering: false), .surfaceElevated)
        XCTAssertEqual(GenreTilePresentation.background(hovering: true), .surfaceHover)
    }

    @MainActor
    func testExplicitClearAlwaysResetsQueryAndModeWhileEscapeKeepsPrecedence() {
        let controller = LibrarySearchController(search: { _ in LibrarySearchResults() })
        controller.updateQuery("needle")
        controller.showAll(.albums)

        controller.clearQuery()

        XCTAssertEqual(controller.query, "")
        XCTAssertEqual(controller.mode, .grouped)
        XCTAssertNil(controller.selectedResultID)

        controller.updateQuery("needle")
        controller.showAll(.songs)
        controller.escape()
        XCTAssertEqual(controller.mode, .grouped)
        XCTAssertEqual(controller.query, "needle")
        controller.escape()
        XCTAssertEqual(controller.query, "")
    }

    private static func snapshot(title: String) -> TrackSnapshot {
        TrackSnapshot(
            id: UUID(), path: "/fake/\(title)", sourcePath: "/fake",
            modificationDate: Date(timeIntervalSince1970: 1), fileSize: 1,
            volumeID: nil, fileID: nil, title: title, artist: "Artist",
            albumArtist: "Artist", albumTitle: "Album", year: 2024,
            duration: 60, hasArtwork: false, metadataVersion: currentMetadataVersion
        )
    }
}
