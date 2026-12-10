import XCTest
@testable import RebornZuneCore

@MainActor
final class Wave2ShortcutTests: XCTestCase {
    func testForwardNewPlaylistAndUndoCommandsReachTheirPublicActions() {
        let router = ResonantRouter(initial: .home)
        let playlists = PlaylistInteractionState()
        var undoCount = 0
        let commands = MacCommandHandler(
            engine: PlaybackEngine(),
            router: router,
            playlistInteraction: playlists,
            onUndo: { undoCount += 1 }
        )

        router.go(.albums)
        router.back()
        commands.perform(.forward)
        XCTAssertEqual(router.route, .albums)

        commands.perform(.newPlaylist)
        XCTAssertEqual(playlists.createRequest, CreatePlaylistRequest(
            trackIDs: [], opensAfterCreation: true))
        playlists.cancelSheets()

        commands.perform(.undo)
        XCTAssertEqual(undoCount, 1)
    }

    func testPresentedPlaylistSheetBlocksBackgroundCommandsIncludingUndo() {
        let router = ResonantRouter(initial: .home)
        let playlists = PlaylistInteractionState()
        var undoCount = 0
        let commands = MacCommandHandler(
            engine: PlaybackEngine(),
            router: router,
            playlistInteraction: playlists,
            onUndo: { undoCount += 1 }
        )
        playlists.requestCreate(opensAfterCreation: true)

        commands.perform(.showAlbums)
        commands.perform(.togglePlayPause)
        commands.perform(.newPlaylist)
        commands.perform(.undo)

        XCTAssertEqual(router.route, .home)
        XCTAssertEqual(undoCount, 0)
        playlists.cancelSheets()
        commands.perform(.showAlbums)
        XCTAssertEqual(router.route, .albums)
    }

    func testFocusRingUsesOuterInkTokenWithLayoutClearance() {
        XCTAssertEqual(ResonantFocusTokens.ringWidth, 2)
        XCTAssertEqual(ResonantFocusTokens.ringOffset, 2)
        XCTAssertEqual(ResonantFocusTokens.layoutClearance, 4)
        XCTAssertEqual(ResonantColorTokens.focusRing, .ink)
    }
}
