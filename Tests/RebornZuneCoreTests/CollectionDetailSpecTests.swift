import SwiftUI
import XCTest
@testable import RebornZuneCore

@MainActor
final class CollectionDetailSpecTests: XCTestCase {
    func testCollectionHeadersMatchThreeWindowSizes() {
        let compact = CollectionDetailMetrics(windowSize: CGSize(width: 900, height: 600))
        XCTAssertEqual(compact.gutter, 32)
        XCTAssertEqual(compact.headingSize, 76)
        XCTAssertEqual(compact.secondaryPivotSize, 30)
        XCTAssertEqual(compact.artSize, 140)
        XCTAssertEqual(compact.headerHeight, 148)
        XCTAssertEqual(compact.spaceBeforeHeader, 12)
        XCTAssertEqual(compact.spaceAfterHeader, 22)
        XCTAssertEqual(compact.actionHeight, 36)

        let regular = CollectionDetailMetrics(windowSize: CGSize(width: 1100, height: 700))
        XCTAssertEqual(regular.gutter, 40)
        XCTAssertEqual(regular.headingSize, 102)
        XCTAssertEqual(regular.secondaryPivotSize, 32)
        XCTAssertEqual(regular.artSize, 176)
        XCTAssertEqual(regular.headerHeight, 192)
        XCTAssertEqual(regular.spaceAfterHeader, 20)

        let wide = CollectionDetailMetrics(windowSize: CGSize(width: 1440, height: 900))
        XCTAssertEqual(wide.gutter, 56)
        XCTAssertEqual(wide.headingSize, 136)
        XCTAssertEqual(wide.secondaryPivotSize, 40)
        XCTAssertEqual(wide.artSize, 244)
        XCTAssertEqual(wide.headerHeight, 260)
        XCTAssertEqual(wide.spaceAfterHeader, 12)
        XCTAssertEqual(wide.actionHeight, 44)
    }

    func testShortWideWindowProtectsFourCompleteSongRows() {
        let metrics = CollectionDetailMetrics(windowSize: CGSize(width: 1440, height: 600))

        XCTAssertLessThan(metrics.headerHeight, 260)
        XCTAssertLessThan(metrics.artSize, 244)
        XCTAssertLessThan(metrics.headingSize, 136)
        XCTAssertEqual(metrics.actionHeight, 36)
        XCTAssertGreaterThanOrEqual(metrics.completeSongRows, 4)
        XCTAssertEqual(CollectionDetailMetrics(
            windowSize: CGSize(width: 900, height: 600)).completeSongRows, 4)
        XCTAssertEqual(CollectionDetailMetrics(
            windowSize: CGSize(width: 1440, height: 900)).completeSongRows, 7)
    }

    func testTitleMeasuresGlyphsAndStepsDownBeforeTruncating() {
        let metrics = CollectionDetailMetrics(windowSize: CGSize(width: 900, height: 600))
        let latin = CollectionDetailTitleLayout.fit(
            text: "A Very Long Artist Name", metrics: metrics, maxWidth: 300
        ) { text, size, isCJK in
            XCTAssertEqual(text, "a very long artist name")
            XCTAssertFalse(isCJK)
            return CGFloat(text.count) * size * 0.25
        }
        XCTAssertEqual(latin.fontSize, 52)
        XCTAssertEqual(latin.displayText, "a very long artist name")
        XCTAssertEqual(latin.accessibilityLabel, "A Very Long Artist Name")
        XCTAssertEqual(latin.tracking, -1.3, accuracy: 0.0001)

        let cjk = CollectionDetailTitleLayout.fit(
            text: "海边室内乐团", metrics: metrics, maxWidth: 220
        ) { text, size, isCJK in
            XCTAssertTrue(isCJK)
            return CGFloat(text.count) * size
        }
        XCTAssertEqual(cjk.fontSize, 36)
        XCTAssertEqual(cjk.displayText, "海边室内乐团")
        XCTAssertEqual(cjk.tracking, 0)

        let wide = CollectionDetailMetrics(windowSize: CGSize(width: 1440, height: 900))
        let truncated = CollectionDetailTitleLayout.fit(
            text: "An Extremely Long Name", metrics: wide, maxWidth: 1
        ) { _, _, _ in 1000 }
        XCTAssertEqual(truncated.fontSize, 80)
    }

    func testArtistUsesNewestUsableReleaseWithoutCatalogueTag() throws {
        let artwork = try XCTUnwrap(makePNG())
        let old = makeAlbum(id: "old", title: "Old", year: 2020, artwork: artwork)
        let newest = makeAlbum(id: "new", title: "New", year: 2025, artwork: artwork)
        let broken = makeAlbum(id: "broken", title: "Broken", year: 2026, artwork: Data("not an image".utf8))
        let artist = Artist(id: "artist", name: "Artist", albums: [old, broken, newest])

        let cover = try XCTUnwrap(CollectionDetailPresentation.newestArtistCover(for: artist))
        XCTAssertEqual(cover.seed, "new")
        XCTAssertNil(cover.catalogTag)
        XCTAssertEqual(CollectionDetailPresentation.artistMetadata(artist: artist), "3 albums · 3 songs")
        XCTAssertEqual(CollectionDetailPresentation.releaseAndSongCounts(releases: 1, songs: 1), "1 album · 1 song")
        XCTAssertNil(CollectionDetailPresentation.newestArtistCover(
            for: Artist(id: "none", name: "None", albums: [broken])))
    }

    func testPlaylistMetadataHasOneCountAndOmitsUnknownRuntime() {
        XCTAssertEqual(CollectionDetailPresentation.playlistMetadata(durations: [60, 61]), "2 songs · 2 min")
        XCTAssertEqual(CollectionDetailPresentation.playlistMetadata(durations: [3661]), "1 song · 1 hr 1 min")
        XCTAssertEqual(CollectionDetailPresentation.playlistMetadata(durations: [60, 0]), "2 songs")
        XCTAssertNil(CollectionDetailPresentation.playlistMetadata(durations: []))
        XCTAssertEqual(CollectionDetailPresentation.emptyPlaylistSentence, "Choose the first song for this playlist.")
    }

    func testArtistPivotStartsOnSongsAndSurvivesChildNavigation() {
        let router = ResonantRouter(initial: .artist("Artist"))
        XCTAssertEqual(router.artistDetailState(for: "Artist").pivot, .songs)

        router.updateArtistDetailState(for: "Artist") {
            $0.pivot = .albums
            $0.albumsScrollOffset = 144
        }
        router.go(.album("album"))
        router.back()

        let restored = router.artistDetailState(for: "Artist")
        XCTAssertEqual(restored.pivot, .albums)
        XCTAssertEqual(restored.albumsScrollOffset, 144)
    }

    func testOpeningArtistAgainStartsOnSongsWhileBackRestoresAlbums() {
        let router = ResonantRouter(initial: .artists)
        router.go(.artist("Artist"))
        router.updateArtistDetailState(for: "Artist") {
            $0.pivot = .albums
            $0.albumsScrollOffset = 144
        }

        router.go(.albums)
        router.go(.artist("Artist"))

        let reopened = router.artistDetailState(for: "Artist")
        XCTAssertEqual(reopened.pivot, .songs)
        XCTAssertEqual(reopened.albumsScrollOffset, 0)
    }

    func testNestedVisitsToSameArtistRestoreTheirOwnNavigationState() {
        let router = ResonantRouter(initial: .artists)
        router.go(.artist("Artist"))
        router.updateArtistDetailState(for: "Artist") {
            $0.pivot = .albums
            $0.songsScrollOffset = 96
            $0.albumsScrollOffset = 144
            $0.focusedTarget = .options("first-entry")
        }

        router.go(.album("album"))
        router.go(.artist("Artist"))
        XCTAssertEqual(router.artistDetailState(for: "Artist").pivot, .songs)
        router.updateArtistDetailState(for: "Artist") {
            $0.songsScrollOffset = 32
            $0.focusedTarget = .track("second-entry")
        }

        router.back()
        router.back()

        let restored = router.artistDetailState(for: "Artist")
        XCTAssertEqual(restored.pivot, .albums)
        XCTAssertEqual(restored.songsScrollOffset, 96)
        XCTAssertEqual(restored.albumsScrollOffset, 144)
        XCTAssertEqual(restored.focusedTarget, .options("first-entry"))
    }

    func testArtistPivotTransitionKeepsVisibleOffsetAndReverseRestorationState() {
        var state = ArtistDetailState()
        state.songsScrollOffset = 224
        state.albumsScrollOffset = 0

        state.beginPivotTransition(to: .albums)

        XCTAssertEqual(state.pivot, .albums)
        XCTAssertEqual(state.songsScrollOffset, 224)
        XCTAssertEqual(state.albumsScrollOffset, 0)
        state.beginPivotTransition(to: .songs)
        XCTAssertEqual(state.songsScrollOffset, 224)
    }

    func testPlaylistReturnRestoresScrollSelectionAndOptionsFocus() {
        let router = ResonantRouter(initial: .playlist("playlist"))
        var interaction = ResonantTrackInteractionState()
        interaction.handle(.singleClick, trackID: "entry-2")
        router.updatePlaylistDetailState(for: "playlist") {
            $0.scrollOffset = 448
            $0.trackInteraction = interaction
            $0.focusedTarget = .options("entry-2")
        }

        router.go(.artist("Artist"))
        router.back()

        let restored = router.playlistDetailState(for: "playlist")
        XCTAssertEqual(restored.scrollOffset, 448)
        XCTAssertEqual(restored.trackInteraction.selectedTrackIDs, ["entry-2"])
        XCTAssertEqual(restored.focusedTarget, .options("entry-2"))
    }

    func testAlbumReturnRestoresScrollSelectionAndOptionsFocus() {
        let router = ResonantRouter(initial: .album("album"))
        var interaction = ResonantTrackInteractionState()
        interaction.handle(.singleClick, trackID: "track-4")
        router.updateAlbumDetailState(for: "album") {
            $0.scrollOffset = 336
            $0.trackInteraction = interaction
            $0.focusedTarget = .options("track-4")
        }

        router.go(.artist("Artist"))
        router.back()

        let restored = router.albumDetailState(for: "album")
        XCTAssertEqual(restored.scrollOffset, 336)
        XCTAssertEqual(restored.trackInteraction.selectedTrackIDs, ["track-4"])
        XCTAssertEqual(restored.focusedTarget, .options("track-4"))
    }

    func testAlbumReturnRestoresHeaderArtistFocusInsteadOfPreviousRow() {
        let router = ResonantRouter(initial: .album("album"))
        var interaction = ResonantTrackInteractionState()
        interaction.handle(.singleClick, trackID: "old-track")
        router.updateAlbumDetailState(for: "album") {
            $0.scrollOffset = 192
            $0.trackInteraction = interaction
            $0.focusedTarget = .artistCredit
        }

        router.go(.artist("Artist"))
        router.back()

        let restored = router.albumDetailState(for: "album")
        XCTAssertEqual(restored.scrollOffset, 192)
        XCTAssertEqual(restored.focusedTarget, .artistCredit)
        XCTAssertNotEqual(restored.focusedTarget, .track("old-track"))
        XCTAssertEqual(restored.trackInteraction.selectedTrackIDs, ["old-track"])
    }

    func testNestedVisitsToSamePlaylistRestoreBackAndForwardState() {
        let router = ResonantRouter(initial: .playlists)
        router.go(.playlist("playlist"))
        var firstInteraction = ResonantTrackInteractionState()
        firstInteraction.handle(.singleClick, trackID: "entry-2")
        router.updatePlaylistDetailState(for: "playlist") {
            $0.scrollOffset = 448
            $0.trackInteraction = firstInteraction
            $0.focusedTarget = .options("entry-2")
        }

        router.go(.playlists)
        router.go(.playlist("playlist"))
        let newVisit = router.playlistDetailState(for: "playlist")
        XCTAssertEqual(newVisit.scrollOffset, 0)
        XCTAssertTrue(newVisit.trackInteraction.selectedTrackIDs.isEmpty)
        XCTAssertNil(newVisit.focusedTarget)
        var secondInteraction = ResonantTrackInteractionState()
        secondInteraction.handle(.singleClick, trackID: "entry-9")
        router.updatePlaylistDetailState(for: "playlist") {
            $0.scrollOffset = 96
            $0.trackInteraction = secondInteraction
            $0.focusedTarget = .track("entry-9")
        }

        router.back()
        router.back()
        var restored = router.playlistDetailState(for: "playlist")
        XCTAssertEqual(restored.scrollOffset, 448)
        XCTAssertEqual(restored.trackInteraction.selectedTrackIDs, ["entry-2"])
        XCTAssertEqual(restored.focusedTarget, .options("entry-2"))

        router.forward()
        router.forward()
        restored = router.playlistDetailState(for: "playlist")
        XCTAssertEqual(restored.scrollOffset, 96)
        XCTAssertEqual(restored.trackInteraction.selectedTrackIDs, ["entry-9"])
        XCTAssertEqual(restored.focusedTarget, .track("entry-9"))
    }

    func testPlaylistRowsShareResolvedEntriesAndPlayingMarker() throws {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: repositoryRoot.appendingPathComponent(
                "Sources/RebornZuneCore/Views/Resonant/Screens/PlaylistScreen.swift"),
            encoding: .utf8)

        XCTAssertTrue(source.contains("let entries = resolvedEntries"))
        XCTAssertTrue(source.contains("let currentPlayingEntryID = PlaylistPlaybackMarker.playingEntryID("))
        XCTAssertTrue(source.contains("ForEach(Array(entries.enumerated())"))
        XCTAssertTrue(source.contains("playing: currentPlayingEntryID == resolved.id"))
        XCTAssertFalse(source.contains("private var playingEntryID: UUID?"))
    }

    func testArtistReturnRestoresTrackSelectionAndFocus() {
        let router = ResonantRouter(initial: .artist("Artist"))
        var interaction = ResonantTrackInteractionState()
        interaction.handle(.singleClick, trackID: "track-4")
        router.updateArtistDetailState(for: "Artist") {
            $0.trackInteraction = interaction
            $0.focusedTarget = .track("track-4")
        }

        router.go(.album("album"))
        router.back()

        let restored = router.artistDetailState(for: "Artist")
        XCTAssertEqual(restored.trackInteraction.selectedTrackIDs, ["track-4"])
        XCTAssertEqual(restored.focusedTarget, .track("track-4"))
    }

    func testArtistSelectionTakesOverKeyboardTarget() {
        var state = ArtistDetailState()
        state.focusedTarget = .options("old-track")
        state.trackInteraction.handle(.singleClick, trackID: "old-track")
        state.trackInteraction.handle(.commandClick, trackID: "new-track")

        state.takeSelectionFocus("new-track")

        XCTAssertEqual(state.focusedTarget, .track("new-track"))
        XCTAssertEqual(state.trackInteraction.selectedTrackIDs, ["old-track", "new-track"])
    }

    func testArtistShuffleFocusSurvivesChildNavigation() {
        let router = ResonantRouter(initial: .artist("Artist"))
        router.updateArtistDetailState(for: "Artist") { $0.focusedTarget = .shuffle }

        router.go(.album("album"))
        router.back()

        XCTAssertEqual(router.artistDetailState(for: "Artist").focusedTarget, .shuffle)
    }

    func testArtistGestureExcludesControlsAndTextAtSequenceStart() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 100),
            styleMask: [.borderless], backing: .buffered, defer: false)
        let content = window.contentView!
        let button = NSButton(frame: NSRect(x: 0, y: 50, width: 100, height: 50))
        let text = NSTextView(frame: NSRect(x: 100, y: 50, width: 100, height: 50))
        let plain = NSView(frame: NSRect(x: 200, y: 0, width: 100, height: 100))
        content.addSubview(button)
        content.addSubview(text)
        content.addSubview(plain)
        content.layoutSubtreeIfNeeded()

        XCTAssertFalse(ArtistGestureExclusion.allows(in: window, at: CGPoint(x: 50, y: 75)))
        XCTAssertFalse(ArtistGestureExclusion.allows(in: window, at: CGPoint(x: 150, y: 75)))
        XCTAssertTrue(ArtistGestureExclusion.allows(in: window, at: CGPoint(x: 250, y: 50)))
    }

    func testArtistGestureExcludesSwiftUIControlAtSequenceStart() {
        final class Regions {
            var value: [CGRect] = []
        }
        let regions = Regions()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 100),
            styleMask: [.borderless], backing: .buffered, defer: false)
        let controller = NSHostingController(rootView:
            Button("Shuffle") {}
                .artistGestureExcluded()
                .coordinateSpace(name: ArtistGestureExclusion.coordinateSpace)
                .onPreferenceChange(ArtistGestureExclusionRegionsKey.self) { regions.value = $0 }
        )
        window.contentViewController = controller
        controller.view.frame = NSRect(x: 0, y: 0, width: 300, height: 100)
        window.layoutIfNeeded()
        controller.view.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date())

        let buttonFrame = regions.value.first
        XCTAssertNotNil(buttonFrame)
        if let buttonFrame {
            XCTAssertFalse(ArtistGestureExclusion.allows(
                at: CGPoint(x: buttonFrame.midX, y: buttonFrame.midY), regions: regions.value))
            XCTAssertTrue(ArtistGestureExclusion.allows(
                at: CGPoint(x: buttonFrame.maxX + 10, y: buttonFrame.midY), regions: regions.value))
        }
    }

    func testPendingOptionsRequestRevealsUnselectedRowAction() {
        XCTAssertTrue(ResonantTrackRow.collectionActionsVisible(
            baseVisibility: false, optionsFocusRequest: 1))
        XCTAssertFalse(ResonantTrackRow.collectionActionsVisible(
            baseVisibility: false, optionsFocusRequest: 0))
    }

    func testVerticalArtistScrollNeverBeginsHorizontalTransition() {
        var state = ArtistPivotScrollState()
        state.begin(excluded: false, start: .songs)
        var beginCount = 0

        let axis = state.update(horizontal: 20, vertical: 60, panelWidth: 900) {
            beginCount += 1
        }

        XCTAssertEqual(axis, .vertical)
        XCTAssertEqual(beginCount, 0)
        XCTAssertEqual(state.gesture?.position, 0)
        state.update(horizontal: 100, vertical: 60, panelWidth: 900) { beginCount += 1 }
        XCTAssertEqual(beginCount, 0)
    }

    func testArtistScrollPhaseFinishesHorizontalGestureAndCancellation() {
        var ended = ArtistPivotScrollState()
        ended.begin(excluded: false, start: .songs)
        ended.update(horizontal: -300, vertical: 0, panelWidth: 900) {}
        var endedTarget: ArtistDetailPivot?
        XCTAssertEqual(ended.finish(
            phase: .ended,
            onCancel: { XCTFail("Ended gesture must not cancel") },
            onEnd: { endedTarget = $0 }), .horizontal)
        XCTAssertEqual(endedTarget, .albums)
        XCTAssertNil(ended.gesture)

        var cancelled = ArtistPivotScrollState()
        cancelled.begin(excluded: false, start: .albums)
        cancelled.update(horizontal: 300, vertical: 0, panelWidth: 900) {}
        var cancelCount = 0
        var cancelledTarget: ArtistDetailPivot?
        XCTAssertEqual(cancelled.finish(
            phase: .cancelled,
            onCancel: { cancelCount += 1 },
            onEnd: { cancelledTarget = $0 }), .horizontal)
        XCTAssertEqual(cancelCount, 1)
        XCTAssertNil(cancelledTarget)
        XCTAssertNil(cancelled.gesture)

        var excluded = ArtistPivotScrollState()
        excluded.begin(excluded: true, start: .songs)
        XCTAssertEqual(excluded.finish(phase: .ended, onCancel: {}, onEnd: { _ in }), .undecided)
        XCTAssertFalse(excluded.isExcluded)
    }

    func testExcludedArtistGestureCannotRestartUntilPhaseEnds() {
        var state = ArtistPivotScrollState()
        state.begin(excluded: true, start: .songs)

        XCTAssertFalse(state.canBegin)
        XCTAssertEqual(state.update(
            horizontal: -300, vertical: 0, panelWidth: 900, onBegin: {}), .undecided)
        XCTAssertFalse(state.canBegin)

        state.finish(phase: .ended, onCancel: {}, onEnd: { _ in })
        XCTAssertTrue(state.canBegin)
        state.begin(excluded: false, start: .songs)
        XCTAssertEqual(state.update(
            horizontal: -300, vertical: 0, panelWidth: 900, onBegin: {}), .horizontal)
    }

    func testArtistScrollUsesLatestPanelWidthAfterResize() {
        var state = ArtistPivotScrollState()
        state.begin(excluded: false, start: .songs)
        state.update(horizontal: -100, vertical: 0, panelWidth: 1000) {}
        state.update(horizontal: -100, vertical: 0, panelWidth: 500) {}

        XCTAssertEqual(state.gesture?.position, 200.0 / 540.0)
    }

    func testArtistResizePreventsStaleChangedAndEndedFromRestartingOldGesture() {
        let input = ArtistGestureInput()
        var state = ArtistPivotScrollState()
        input.updateWindowSize(CGSize(width: 900, height: 600)) { state.cancelForResize() }
        state.begin(excluded: false, start: .songs)
        state.update(horizontal: -300, vertical: 0, panelWidth: 900) {}
        var staleTarget: ArtistDetailPivot?

        input.updateWindowSize(CGSize(width: 1440, height: 900)) { state.cancelForResize() }

        XCTAssertTrue(input.mouseSequenceExcluded)
        XCTAssertFalse(state.canBegin)
        if state.canBegin { state.begin(excluded: false, start: .songs) }
        state.update(horizontal: -400, vertical: 0, panelWidth: 1328) {
            XCTFail("Stale changed must not restart the transition")
        }
        XCTAssertNil(state.gesture)
        state.finish(phase: .ended, onCancel: {}, onEnd: { staleTarget = $0 })
        XCTAssertNil(staleTarget)

        XCTAssertTrue(state.canBegin)
        state.begin(excluded: false, start: .songs)
        XCTAssertEqual(state.update(
            horizontal: -400, vertical: 0, panelWidth: 1328, onBegin: {}), .horizontal)
        input.mouseUp()
        XCTAssertFalse(input.mouseSequenceExcluded)
    }

    func testArtistAlbumsRestartAtTopAfterReturningToSongs() {
        var state = ArtistDetailState()
        state.albumsScrollOffset = 144
        state.beginPivotTransition(to: .songs)
        state.beginPivotTransition(to: .albums)

        XCTAssertEqual(state.albumsScrollOffset, 0)
    }

    func testTitleDragCancelsClickAndResetsForOrdinaryClick() {
        var interaction = TrackTitleInteractionState()
        XCTAssertTrue(interaction.allowsClick)

        interaction.update(translation: CGSize(width: 124, height: 0))
        XCTAssertFalse(interaction.allowsClick)
        interaction.reset()
        XCTAssertTrue(interaction.allowsClick)

        interaction.update(translation: CGSize(width: 3, height: 0))
        XCTAssertTrue(interaction.allowsClick)
    }

    func testTitleClickSuppressesDuplicateRowSelectionUntilMouseUp() {
        var interaction = TrackTitleInteractionState()
        XCTAssertTrue(interaction.allowsRowSelection)

        interaction.markClickHandled()
        XCTAssertFalse(interaction.allowsRowSelection)

        interaction.reset()
        XCTAssertTrue(interaction.allowsRowSelection)
    }

    func testSharedRowHintsOnlyAdvertiseAvailableShortcuts() {
        XCTAssertEqual(
            ResonantTrackRow.accessibilityHint(
                for: .playlist, hasPlayAction: true, disabled: false),
            "Return to play. Shift F10 for song options. Option Up or Down to reorder.")
        XCTAssertEqual(
            ResonantTrackRow.accessibilityHint(
                for: .playlist, hasPlayAction: true, disabled: true),
            "Shift F10 for song options. Option Up or Down to reorder.")
        XCTAssertEqual(
            ResonantTrackRow.accessibilityHint(
                for: .album, hasPlayAction: true, disabled: false),
            "Return to play. Shift F10 for song options.")
        XCTAssertNil(ResonantTrackRow.accessibilityHint(
            for: .upNext, hasPlayAction: false, disabled: false))
    }

    func testCollectionContextMenuUsesOptionsActionOrder() {
        let track = Music(
            id: "track", url: URL(fileURLWithPath: "/tmp/track.m4a"), title: "Track",
            artist: "Artist", albumArtist: "Artist", albumTitle: "Album", year: nil,
            duration: 60, artworkData: nil)
        let row = ResonantTrackRow(
            variant: .playlist,
            track: track,
            playlistActions: PlaylistActions(playlists: [], onAdd: { _, _ in }, onNew: { _ in }),
            onPlay: {},
            onRemove: {},
            onOpenAlbum: {},
            onOpenArtist: {})

        let entries = row.contextMenuEntries
        XCTAssertEqual(entries.filter { !$0.isDivider }.map(\.title), [
            "Play Now", "Play Next", "Add to Queue", "Add to Playlist",
            "Go to Album", "Go to Artist", "Remove from Playlist"
        ])
        XCTAssertTrue(entries[6].isDivider)
    }

    func testMissingTrackDisablesPlaybackEntriesButKeepsSafeActionsEnabled() {
        let playback = AlbumMenuEntry(title: "Play Now", action: {}, isEnabled: false)
        let remove = AlbumMenuEntry(title: "Remove from Playlist") {}

        XCTAssertFalse(playback.isEnabled)
        XCTAssertTrue(remove.isEnabled)
    }

    func testArtistTransitionCapturesOriginBeforeMouseDrag() {
        let transition = ArtistPivotTransition(start: .songs, startOffset: 240)

        XCTAssertEqual(transition.verticalOffset(for: .songs, songsOffset: 240), 0)
        XCTAssertEqual(transition.verticalOffset(for: .albums, songsOffset: 240), 240)
    }

    func testArtistPanelsUseIndependentOffsetsFromTheFirstFrame() {
        XCTAssertEqual(ArtistPivotMotion.panelVerticalOffset(
            for: .songs, start: .songs, startOffset: 168, songsOffset: 168), 0)
        XCTAssertEqual(ArtistPivotMotion.panelVerticalOffset(
            for: .albums, start: .songs, startOffset: 168, songsOffset: 168), 168)
        XCTAssertEqual(ArtistPivotMotion.panelVerticalOffset(
            for: .albums, start: .albums, startOffset: 80, songsOffset: 168), 0)
        XCTAssertEqual(ArtistPivotMotion.panelVerticalOffset(
            for: .songs, start: .albums, startOffset: 80, songsOffset: 168), -88)
    }

    func testArtistPivotCompletionPreservesOriginUnlessActuallyEnteringAlbums() {
        var cancelledSongs = ArtistPivotGesture(start: .songs)
        cancelledSongs.update(horizontal: -100, vertical: 0, panelWidth: 900)
        XCTAssertEqual(cancelledSongs.releaseTarget, .songs)
        XCTAssertEqual(cancelledSongs.finalScrollOffset(
            startOffset: 168, targetOffset: 0), 168)

        var cancelledAlbums = ArtistPivotGesture(start: .albums)
        cancelledAlbums.update(horizontal: 100, vertical: 0, panelWidth: 900)
        XCTAssertEqual(cancelledAlbums.releaseTarget, .albums)
        XCTAssertEqual(cancelledAlbums.finalScrollOffset(
            startOffset: 240, targetOffset: 0), 240)

        var enteredAlbums = ArtistPivotGesture(start: .songs)
        enteredAlbums.update(horizontal: -300, vertical: 0, panelWidth: 900)
        XCTAssertEqual(enteredAlbums.releaseTarget, .albums)
        XCTAssertEqual(enteredAlbums.finalScrollOffset(
            startOffset: 168, targetOffset: 999), 0)

        var returnedSongs = ArtistPivotGesture(start: .albums)
        returnedSongs.update(horizontal: 300, vertical: 0, panelWidth: 900)
        XCTAssertEqual(returnedSongs.releaseTarget, .songs)
        XCTAssertEqual(returnedSongs.finalScrollOffset(
            startOffset: 240, targetOffset: 168), 168)
    }

    func testArtistControlRegionsUseTopLeftCoordinates() {
        let regions = [CGRect(x: 20, y: 30, width: 40, height: 20)]

        XCTAssertFalse(ArtistGestureExclusion.allows(
            at: CGPoint(x: 30, y: 170), regions: regions, coordinateHeight: 200))
        XCTAssertTrue(ArtistGestureExclusion.allows(
            at: CGPoint(x: 30, y: 170), regions: regions))
    }

    func testArtistGestureConvertsWindowPointsIntoLocalControlRegions() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 500),
            styleMask: [.borderless], backing: .buffered, defer: false)
        let container = NSView(frame: NSRect(x: 40, y: 100, width: 300, height: 300))
        let playerButton = NSButton(frame: NSRect(x: 0, y: 0, width: 500, height: 72))
        window.contentView?.addSubview(container)
        window.contentView?.addSubview(playerButton)
        let regions = [CGRect(x: 20, y: 30, width: 40, height: 20)]
        let controlPoint = CGPoint(x: 90, y: 360)

        XCTAssertFalse(ArtistGestureExclusion.allows(
            in: window, at: controlPoint, regions: regions, coordinateView: container))
        XCTAssertTrue(ArtistGestureExclusion.allows(
            in: window, at: CGPoint(x: 240, y: 300), regions: regions, coordinateView: container))
        XCTAssertFalse(ArtistGestureExclusion.allows(
            in: window, at: CGPoint(x: 250, y: 36), regions: regions, coordinateView: container))
    }

    func testArtistPivotThresholdTracksScaledPanelTravel() {
        for scale in [0.75, 1.0, 1.5] {
            let travel = 900 * scale + 40
            var below = ArtistPivotGesture(start: .songs)
            below.update(horizontal: -travel * 0.2599, vertical: 0, panelWidth: 900 * scale)
            XCTAssertEqual(below.releaseTarget, .songs)

            var beyond = ArtistPivotGesture(start: .songs)
            beyond.update(horizontal: -travel * 0.2601, vertical: 0, panelWidth: 900 * scale)
            XCTAssertEqual(beyond.releaseTarget, .albums)
        }
    }

    func testArtistGestureLocksAxisAndCommitsOnlyPastTwentySixPercent() {
        var gesture = ArtistPivotGesture(start: .songs)
        XCTAssertEqual(gesture.update(horizontal: 20, vertical: 60, panelWidth: 900), .vertical)
        XCTAssertEqual(gesture.position, 0)

        gesture = ArtistPivotGesture(start: .songs)
        XCTAssertEqual(gesture.update(horizontal: -100, vertical: 20, panelWidth: 900), .horizontal)
        XCTAssertEqual(gesture.position, 100.0 / 940.0, accuracy: 0.0001)
        XCTAssertEqual(gesture.releaseTarget, .songs)

        gesture.update(horizontal: -300, vertical: 20, panelWidth: 900)
        XCTAssertEqual(gesture.releaseTarget, .albums)
        gesture.update(horizontal: 100, vertical: 0, panelWidth: 900)
        XCTAssertEqual(gesture.position, 0)
        XCTAssertEqual(gesture.releaseTarget, .songs)

        gesture = ArtistPivotGesture(start: .albums)
        gesture.update(horizontal: 300, vertical: 0, panelWidth: 900)
        XCTAssertEqual(gesture.releaseTarget, .songs)
        gesture.cancel()
        XCTAssertEqual(gesture.position, 1)
        XCTAssertEqual(gesture.releaseTarget, .albums)
    }

    func testUnlockedArtistDragRestoresPivotAndAllowsHorizontalHandoff() {
        var position = 0.4
        var gesture: ArtistPivotGesture? = ArtistPivotGesture(start: .albums)
        gesture?.update(horizontal: 0, vertical: 40, panelWidth: 900)

        ArtistPivotMotion.cancelUnlockedGesture(
            position: &position, pivot: .albums, gesture: &gesture)

        XCTAssertEqual(position, 1)
        XCTAssertNil(gesture)
        gesture = ArtistPivotGesture(start: .songs)
        gesture?.update(horizontal: -300, vertical: 0, panelWidth: 900)
        XCTAssertEqual(gesture?.axis, .horizontal)
    }

    func testArtistSettlingUsesSpecifiedCurveAndReducedMotionCanSkipIt() {
        let halfway = ArtistPivotMotion.position(from: 0, to: 1, elapsed: 0.25)
        XCTAssertEqual(halfway, 1 - (1 + 14 * 0.25) * exp(-14 * 0.25), accuracy: 0.0001)
        XCTAssertEqual(ArtistPivotMotion.position(from: 0.4, to: 1, elapsed: 8.0 / 14.0), 1)
        XCTAssertEqual(ArtistPivotMotion.position(from: 0, to: 1, elapsed: 0.25, reduceMotion: true), 1)
        XCTAssertEqual(ArtistPivotMotion.settleDuration, 8.0 / 14.0)
    }

    func testCollectionTrackRowsUseSpecifiedTypeAndReservedOptionsColumn() {
        XCTAssertEqual(CollectionTrackRowLayout.titleSize, 22)
        XCTAssertEqual(CollectionTrackRowLayout.titleLineHeight, 25)
        XCTAssertEqual(CollectionTrackRowLayout.bylineSize, 16)
        XCTAssertEqual(CollectionTrackRowLayout.bylineLineHeight, 19)
        XCTAssertEqual(CollectionTrackRowLayout.albumSize, 18)
        XCTAssertEqual(CollectionTrackRowLayout.albumLineHeight, 22)
        XCTAssertEqual(CollectionTrackRowLayout.optionsWidth, 84)
        XCTAssertEqual(CollectionTrackRowLayout.secondaryColor.rgb, 0xBDB8B1)
        XCTAssertFalse(ResonantTrackRow.Variant.artist.showsArtistByline)
        XCTAssertTrue(ResonantTrackRow.Variant.playlist.showsArtistByline)
        XCTAssertFalse(ResonantTrackRow.Variant.playlist.showsDragHandle)
        XCTAssertEqual(ResonantTrackRow.Variant.playlist.rowHeight(windowWidth: 900), 56)
    }

    func testModifiedTrackSelectionSupportsCommandAndShiftWithoutLosingSelection() {
        var state = ResonantTrackInteractionState()
        let ids = ["one", "two", "three", "four"]
        state.handle(.singleClick, trackID: "two")
        state.handle(.commandClick, trackID: "four", orderedTrackIDs: ids)
        XCTAssertEqual(state.selectedTrackIDs, ["two", "four"])
        state.handle(.shiftClick, trackID: "three", orderedTrackIDs: ids)
        XCTAssertEqual(state.selectedTrackIDs, ["two", "three"])
        XCTAssertEqual(state.selectedTrackID, "three")
        state.handle(.returnKey, trackID: "three", orderedTrackIDs: ids)
        XCTAssertEqual(state.selectedTrackIDs, ["two", "three"])
    }

    func testPlaylistKeyboardReorderMovesWithinBounds() {
        XCTAssertEqual(PlaylistInsertionPolicy.keyboardDestination(
            sourceIndex: 1, itemCount: 4, offset: -1), 0)
        XCTAssertEqual(PlaylistInsertionPolicy.keyboardDestination(
            sourceIndex: 1, itemCount: 4, offset: 1), 2)
        XCTAssertNil(PlaylistInsertionPolicy.keyboardDestination(
            sourceIndex: 0, itemCount: 4, offset: -1))
        XCTAssertNil(PlaylistInsertionPolicy.keyboardDestination(
            sourceIndex: 3, itemCount: 4, offset: 1))
    }

    private func makeAlbum(id: String, title: String, year: Int, artwork: Data?) -> Album {
        Album(id: id, title: title, albumArtist: "Artist", year: year, tracks: [
            Music(id: "\(id)-track", url: URL(fileURLWithPath: "/tmp/\(id)"), title: title,
                  artist: "Artist", albumArtist: "Artist", albumTitle: title, year: year,
                  duration: 0, artworkData: artwork),
        ])
    }

    private func makePNG() -> Data? {
        let image = NSImage(size: NSSize(width: 2, height: 2))
        image.lockFocus()
        NSColor.systemBlue.setFill()
        NSRect(x: 0, y: 0, width: 2, height: 2).fill()
        image.unlockFocus()
        return image.tiffRepresentation.flatMap {
            NSBitmapImageRep(data: $0)?.representation(using: .png, properties: [:])
        }
    }
}
