import XCTest
@testable import RebornZuneCore

final class PlayerSpecAlignmentTests: XCTestCase {
    func testWindowFloorAndDebugTargetUseWholeWindowGeometry() {
        XCTAssertEqual(ResonantWindowGeometry.minimumFrameSize, CGSize(width: 900, height: 600))
        XCTAssertEqual(
            ResonantWindowGeometry.clampedFrameSize(CGSize(width: 900, height: 600)),
            CGSize(width: 900, height: 600)
        )
        XCTAssertEqual(
            ResonantWindowGeometry.clampedFrameSize(CGSize(width: 700, height: 500)),
            CGSize(width: 900, height: 600)
        )
        XCTAssertEqual(
            ResonantWindowGeometry.clampedFrameSize(CGSize(width: 1440, height: 900)),
            CGSize(width: 1440, height: 900)
        )
    }

    func testMiniPlayerCentersTransportAndKeepsCompactColumnsInsideGutters() {
        for width in [900.0, 1000.0, 1440.0] as [CGFloat] {
            let centerWidth = MiniPlayerLayout.centerColumnWidth(windowWidth: width, duration: 252)
            let sideWidth = MiniPlayerLayout.sideColumnWidth(windowWidth: width, duration: 252, scale: 1)
            let centerMinX = (width - centerWidth) / 2

            XCTAssertEqual(centerMinX + centerWidth / 2, width / 2)
            XCTAssertGreaterThanOrEqual(centerMinX, MiniPlayerLayout.horizontalPadding(windowWidth: width) + sideWidth)
            XCTAssertGreaterThanOrEqual(
                width - MiniPlayerLayout.horizontalPadding(windowWidth: width) - sideWidth,
                centerMinX + centerWidth
            )
        }
        XCTAssertEqual(MiniPlayerLayout.sideColumnWidth(windowWidth: 900, duration: 252, scale: 1), 250)
        XCTAssertEqual(MiniPlayerLayout.sideColumnWidth(windowWidth: 1440, duration: 252, scale: 1), 432)
    }

    func testVolumeControlDoesNotDisplayNumericPercentage() throws {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: repositoryRoot.appending(
                path: "Sources/RebornZuneCore/Views/Resonant/InlineVolumeControl.swift"
            ),
            encoding: .utf8
        )
        XCTAssertTrue(source.contains(".accessibilityValue"))
        XCTAssertFalse(source.contains("ResonantText"))
    }

    func testCompactNowPlayingContentStaysInsideCompactGutters() {
        XCTAssertEqual(NowPlayingLayout.contentWidth(windowWidth: 900, showsRail: false), 836)
        XCTAssertEqual(NowPlayingLayout.contentTrailingEdge(windowWidth: 900, showsRail: false), 868)
        XCTAssertEqual(NowPlayingLayout.contentWidth(windowWidth: 1440, showsRail: true), 976)
        XCTAssertEqual(NowPlayingLayout.contentTrailingEdge(windowWidth: 1440, showsRail: true), 1032)
    }

    func testCompactDrawerFrameEndsAtWindowEdge() {
        let frame = NowPlayingLayout.drawerFrame(windowSize: CGSize(width: 900, height: 600))
        XCTAssertEqual(frame, CGRect(x: 540, y: 0, width: 360, height: 600))
        XCTAssertEqual(frame.maxX, 900)
    }

    func testMiniPlayerArtistSubtitleUsesOriginalCaseWithoutAlbum() {
        let track = Music(
            id: "subtitle",
            url: URL(fileURLWithPath: "/tmp/subtitle.m4a"),
            title: "Track",
            artist: "Wayne Holloway",
            albumArtist: nil,
            albumTitle: "Long Island City",
            year: 2024,
            duration: 60,
            artworkData: nil
        )
        XCTAssertEqual(MiniPlayerLayout.artistSubtitle(for: track), "Wayne Holloway")
        XCTAssertEqual(MiniPlayerLayout.artistSubtitleSize, 16)
        XCTAssertEqual(MiniPlayerLayout.artistSubtitleLineHeight, 20)
    }

    func testNowPlayingSourceEyebrowAndHeaderGeometry() {
        XCTAssertEqual(
            NowPlayingLayout.sourceEyebrow(albumTitle: "Long Island City", year: 2024),
            "FROM Long Island City · 2024"
        )
        XCTAssertEqual(
            NowPlayingLayout.sourceEyebrow(albumTitle: "Long Island City", year: nil),
            "FROM Long Island City"
        )
        XCTAssertNil(NowPlayingLayout.sourceEyebrow(albumTitle: nil, year: 2024))
        XCTAssertEqual(NowPlayingLayout.backHeaderTopInset, 10)
    }

    @MainActor
    func testMiniPlayerArtistFontIsBarlowRegularAtSixteenPoints() {
        let font = MiniPlayerArtistText.font(for: "Wayne Holloway", scale: 1)
        XCTAssertEqual(font.pointSize, 16)
        XCTAssertEqual(font.fontName, "BarlowCondensed-Regular")

        let cjkFont = MiniPlayerArtistText.font(for: "林夕岚", scale: 1)
        XCTAssertEqual(cjkFont.pointSize, 16)
        XCTAssertNotEqual(cjkFont.fontName, "BarlowCondensed-Regular")
    }

    @MainActor
    func testUpNextDropDestinationHandlesDownwardAndUpwardDrags() {
        let tracks = (0..<4).map { index in
            Music(
                id: "drag-\(index)",
                url: URL(fileURLWithPath: "/tmp/drag-\(index).m4a"),
                title: "Drag \(index)",
                artist: nil,
                albumArtist: nil,
                albumTitle: nil,
                year: nil,
                duration: 60,
                artworkData: nil
            )
        }
        let downward = PlaybackEngine()
        downward.setQueue(tracks)
        XCTAssertEqual(NowPlayingLayout.dropDestination(source: 0, destination: 1), 2)
        downward.moveUpNext(
            fromOffsets: IndexSet(integer: 0),
            toOffset: NowPlayingLayout.dropDestination(source: 0, destination: 1)
        )
        XCTAssertEqual(downward.upNext.map(\.id), ["drag-2", "drag-1", "drag-3"])

        let upward = PlaybackEngine()
        upward.setQueue(tracks)
        XCTAssertEqual(NowPlayingLayout.dropDestination(source: 2, destination: 0), 0)
        upward.moveUpNext(
            fromOffsets: IndexSet(integer: 2),
            toOffset: NowPlayingLayout.dropDestination(source: 2, destination: 0)
        )
        XCTAssertEqual(upward.upNext.map(\.id), ["drag-3", "drag-1", "drag-2"])
    }

    func testUpNextMetadataUsesLiveCountAndWholeRemainingMinutes() {
        let boardDurations = [192, 280, 235, 362, 260, 348, 213] as [TimeInterval]
        XCTAssertEqual(UpNextPresentation.headerMeta(durations: boardDurations), "7 · 31 MIN")
        XCTAssertEqual(UpNextPresentation.headerMeta(durations: [60]), "1 · 1 MIN")
        XCTAssertEqual(UpNextPresentation.headerMeta(durations: []), "0 · 0 MIN")
    }

    func testUpNextFooterHintsMatchRailAndDrawerBoards() {
        XCTAssertEqual(
            UpNextPresentation.footerHint(for: .rail),
            "DRAG TO REORDER · ⌫ REMOVE · ⌘Z UNDO"
        )
        XCTAssertEqual(
            UpNextPresentation.footerHint(for: .overlay),
            "ESC CLOSE · DRAG TO REORDER"
        )
    }

    @MainActor
    func testSaveUpNextRequestsPlaylistWithOnlyUpcomingTracksInOrder() {
        let engine = PlaybackEngine()
        let tracks = (0..<3).map { index in
            Music(
                id: "track-\(index)",
                url: URL(fileURLWithPath: "/tmp/track-\(index).m4a"),
                title: "Track \(index)",
                artist: nil,
                albumArtist: nil,
                albumTitle: nil,
                year: nil,
                duration: 60,
                artworkData: nil
            )
        }
        engine.setQueue(tracks)
        let interaction = PlaylistInteractionState()

        interaction.requestSaveUpNext(engine.upNext)

        XCTAssertEqual(interaction.createRequest?.trackIDs, ["track-1", "track-2"])
        XCTAssertEqual(interaction.createRequest?.opensAfterCreation, false)
    }

    @MainActor
    func testRemovingUpNextRowUpdatesQueueAndLiveMetadata() {
        let engine = PlaybackEngine()
        let tracks = (0..<3).map { index in
            Music(
                id: "remove-\(index)",
                url: URL(fileURLWithPath: "/tmp/remove-\(index).m4a"),
                title: "Remove \(index)",
                artist: nil,
                albumArtist: nil,
                albumTitle: nil,
                year: nil,
                duration: 60,
                artworkData: nil
            )
        }
        engine.setQueue(tracks)

        engine.removeUpNext(at: 0)

        XCTAssertEqual(engine.currentItem?.id, "remove-0")
        XCTAssertEqual(engine.upNext.map(\.id), ["remove-2"])
        XCTAssertEqual(UpNextPresentation.headerMeta(durations: engine.upNext.map(\.duration)), "1 · 1 MIN")
    }
}
