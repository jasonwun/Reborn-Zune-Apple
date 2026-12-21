import XCTest
@testable import RebornZuneCore

@MainActor
final class PlaylistInteractionTests: XCTestCase {
    func testStandaloneCreateNavigatesButTrackMenuCreateStaysInPlace() {
        let state = PlaylistInteractionState()
        let router = ResonantRouter(initial: .album("album"))
        let playlistID = UUID()

        state.requestCreate(trackIDs: ["track"], opensAfterCreation: false)
        state.completeCreation(with: playlistID, router: router)
        XCTAssertEqual(router.route, .album("album"))
        XCTAssertNil(state.createRequest)

        state.requestCreate(opensAfterCreation: true)
        state.completeCreation(with: playlistID, router: router)
        XCTAssertEqual(router.route, .playlist(playlistID.uuidString))
    }

    func testDeleteReturnsOnlyMatchingDetailToGridAndEscapeCancelsSheets() {
        let state = PlaylistInteractionState()
        let playlistID = UUID()
        let otherID = UUID()
        let router = ResonantRouter(initial: .playlist(playlistID.uuidString))
        state.requestCreate(trackIDs: ["track"], opensAfterCreation: false)
        state.requestRename(playlistID: playlistID, currentName: "Name")
        state.requestDeletion(playlistID: playlistID)
        state.requestTrackPicker(playlistID: playlistID)

        state.cancelSheets()
        XCTAssertNil(state.createRequest)
        XCTAssertNil(state.renameRequest)
        XCTAssertNil(state.deletePlaylistID)
        XCTAssertNil(state.trackPickerPlaylistID)
        XCTAssertEqual(router.route, .playlist(playlistID.uuidString))

        state.requestDeletion(playlistID: otherID)
        state.completeDeletion(router: router)
        XCTAssertEqual(router.route, .playlist(playlistID.uuidString))
        state.requestDeletion(playlistID: playlistID)
        state.completeDeletion(router: router)
        XCTAssertEqual(router.route, .playlists)
    }

    func testDuplicateTrackOptionsUseDistinctEntryIdentity() {
        let track = Music(
            id: "same-track", url: URL(fileURLWithPath: "/tmp/same.m4a"), title: "Same",
            artist: nil, albumArtist: nil, albumTitle: nil, year: nil,
            duration: 1, artworkData: nil)
        let first = PlaylistResolvedEntry(
            entry: StoredPlaylistEntry(orderIndex: 0, musicID: track.id), track: track)
        let second = PlaylistResolvedEntry(
            entry: StoredPlaylistEntry(orderIndex: 1, musicID: track.id), track: track)
        let focusedID = second.id.uuidString

        XCTAssertFalse(PlaylistEntryFocus.matches(focusedID, entry: first))
        XCTAssertTrue(PlaylistEntryFocus.matches(focusedID, entry: second))
        XCTAssertEqual(
            PlaylistEntryFocus.entry(withID: focusedID, entries: [first, second])?.id,
            second.id)
        XCTAssertFalse(PlaylistEntryFocus.shouldClearOptions(
            focusedEntryID: second.id.uuidString, focusedOptionsEntryID: focusedID))
        XCTAssertTrue(PlaylistEntryFocus.shouldClearOptions(
            focusedEntryID: first.id.uuidString, focusedOptionsEntryID: focusedID))
    }

    func testModifiedSelectionTakesOverReorderFocus() {
        let oldEntry = "F0412F71-B170-444E-9B25-62EA9BAF976C"
        let newEntry = "618A434B-0000-4000-8000-000000000003"
        var state = PlaylistDetailState()
        state.focusedTarget = .options(oldEntry)
        state.trackInteraction.handle(.singleClick, trackID: oldEntry)
        state.trackInteraction.handle(
            .shiftClick, trackID: newEntry, orderedTrackIDs: [oldEntry, newEntry])

        state.takeSelectionFocus(newEntry)

        XCTAssertEqual(state.focusedTarget, .track(newEntry))
        XCTAssertEqual(state.trackInteraction.selectedTrackIDs, [oldEntry, newEntry])
    }

    func testCreationFeedbackDistinguishesEmptyCreationFromAddingTracks() {
        let state = PlaylistInteractionState()

        state.showCreationFeedback(to: "夜航电台", trackCount: 0)
        XCTAssertEqual(state.feedback?.message, "Created 夜航电台")

        state.showCreationFeedback(to: "夜航电台", trackCount: 2)
        XCTAssertEqual(state.feedback?.message, "Added to 夜航电台")
    }

    func testAddingShowsNamedNonmodalFeedback() {
        let state = PlaylistInteractionState()
        state.showAddedFeedback(to: "Late Night")
        XCTAssertEqual(state.addedFeedback, "Added to Late Night")
        XCTAssertEqual(state.feedback?.duration, 4)
        state.clearFeedback("Added to Late Night")
        XCTAssertNil(state.addedFeedback)
    }

    func testInsertionIndicatorUsesExactTopOrBottomEdge() {
        XCTAssertEqual(PlaylistInsertionPolicy.edge(locationY: 31, rowHeight: 64), .top)
        XCTAssertEqual(PlaylistInsertionPolicy.edge(locationY: 32, rowHeight: 64), .bottom)
        XCTAssertEqual(PlaylistInsertionPolicy.edge(locationY: 63, rowHeight: 64), .bottom)
    }

    func testInsertionIndicatorAndDropShareDestinationParity() {
        XCTAssertEqual(PlaylistInsertionPolicy.destination(
            sourceIndex: 0, targetIndex: 2, edge: .top), 1)
        XCTAssertEqual(PlaylistInsertionPolicy.destination(
            sourceIndex: 0, targetIndex: 2, edge: .bottom), 2)
        XCTAssertEqual(PlaylistInsertionPolicy.destination(
            sourceIndex: 3, targetIndex: 1, edge: .top), 1)
        XCTAssertEqual(PlaylistInsertionPolicy.destination(
            sourceIndex: 3, targetIndex: 1, edge: .bottom), 2)
    }

    func testInsertionTargetStaysNilWhenDropUpdatedArrivesAfterPerformDrop() {
        var state = PlaylistDragState()
        state.dropEntered(entryID: "target", locationY: 31, rowHeight: 64)
        XCTAssertEqual(
            state.insertionTarget,
            PlaylistInsertionTarget(entryID: "target", edge: .top)
        )

        state.performDrop()
        state.dropUpdated(entryID: "target", locationY: 48, rowHeight: 64)

        XCTAssertNil(state.insertionTarget)
        XCTAssertNil(state.activeDragEntryID)
    }

    func testUndoableFeedbackRunsLatestActionAndErrorsRemainUntilDismissed() {
        let state = PlaylistInteractionState()
        var undoCount = 0

        state.showUndoableFeedback("Deleted Late Night") { undoCount += 1 }

        XCTAssertEqual(state.feedback?.duration, 8)
        XCTAssertEqual(state.feedback?.actionTitle, "Undo")
        XCTAssertTrue(state.performUndo())
        XCTAssertEqual(undoCount, 1)
        XCTAssertNil(state.feedback)
        XCTAssertFalse(state.performUndo())

        state.showError("Couldn’t save playlist")
        XCTAssertNil(state.feedback?.duration)
        XCTAssertTrue(state.feedback?.isError == true)
        state.dismissFeedback(state.feedback?.id)
        XCTAssertNil(state.feedback)
    }
}
