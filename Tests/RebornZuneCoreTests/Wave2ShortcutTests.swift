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

    func testAlbumAndArtistBackReturnToTheirSourcesAndSheetsKeepPrecedence() {
        let router = ResonantRouter(initial: .home)
        let playlists = PlaylistInteractionState()
        let commands = MacCommandHandler(
            engine: PlaybackEngine(), router: router, playlistInteraction: playlists)
        router.go(.albums)
        router.go(.album("album"))
        playlists.requestCreate(opensAfterCreation: true)

        commands.perform(.back)
        XCTAssertEqual(router.route, .album("album"))
        playlists.cancelSheets()
        commands.perform(.back)
        XCTAssertEqual(router.route, .albums)

        router.go(.artists)
        router.go(.artist("Artist"))
        commands.perform(.back)
        XCTAssertEqual(router.route, .artists)
    }

    func testGenreAndPlaylistEscapeRoutesAndModalPrecedence() {
        let router = ResonantRouter(initial: .home)
        let playlists = PlaylistInteractionState()
        let commands = MacCommandHandler(
            engine: PlaybackEngine(), router: router, playlistInteraction: playlists)

        router.go(.search)
        router.go(.genre("Jazz"))
        XCTAssertEqual(ResonantDetailEscapePolicy.fallbackRoute(for: router.route), .search)
        commands.perform(.back)
        XCTAssertEqual(router.route, .search)

        router.go(.playlists)
        router.go(.playlist("playlist"))
        XCTAssertEqual(ResonantDetailEscapePolicy.fallbackRoute(for: router.route), .playlists)
        playlists.requestCreate(opensAfterCreation: true)
        XCTAssertFalse(ResonantDetailEscapePolicy.allowsEscape(
            route: router.route, isPresentingSheet: playlists.isPresentingSheet))
        playlists.cancelSheets()
        XCTAssertTrue(ResonantDetailEscapePolicy.allowsEscape(
            route: router.route, isPresentingSheet: playlists.isPresentingSheet))
        commands.perform(.back)
        XCTAssertEqual(router.route, .playlists)

        var drawer = UpNextInteractionState()
        drawer.toggle()
        XCTAssertEqual(drawer.handleEscape(at: 900), .dismissUpNext)
        XCTAssertFalse(drawer.isOpen)
        XCTAssertEqual(drawer.handleEscape(at: 900), .exitNowPlaying)
    }

    func testAlbumMenuDismissalDefersEscapeUntilNextRunLoop() async {
        let state = AlbumMenuPresentationState.shared
        state.isOpen = true
        defer { state.isOpen = false }

        state.closeAfterDismissal()

        XCTAssertFalse(ResonantDetailEscapePolicy.allowsEscape(
            route: .album("album"),
            isPresentingSheet: false,
            isPresentingMenu: state.isOpen
        ))
        await Task.yield()
        XCTAssertFalse(state.isOpen)
        XCTAssertTrue(ResonantDetailEscapePolicy.allowsEscape(
            route: .album("album"),
            isPresentingSheet: false,
            isPresentingMenu: state.isOpen
        ))
    }

    func testDismissedAlbumMenuSuppressesOnlyStaleEscapeNotLaterSecondEscape() async {
        let staleState = AlbumMenuPresentationState()
        staleState.isOpen = true
        staleState.closeAfterDismissal(at: 100)
        await Task.yield()
        XCTAssertFalse(staleState.isOpen)
        XCTAssertTrue(staleState.shouldSuppressEscape(eventTimestamp: 99.95),
                      "an Esc event generated before menu dismissal is stale and suppressed")

        let laterState = AlbumMenuPresentationState()
        laterState.isOpen = true
        laterState.closeAfterDismissal(at: 100)
        await Task.yield()
        XCTAssertFalse(laterState.isOpen)
        XCTAssertFalse(laterState.shouldSuppressEscape(eventTimestamp: 100.05),
                       "a fresh second Esc pressed 50ms after menu closed is not swallowed")

        let closingEventState = AlbumMenuPresentationState()
        closingEventState.isOpen = true
        closingEventState.closeAfterDismissal(at: 100)
        await Task.yield()
        XCTAssertTrue(closingEventState.shouldSuppressEscape(eventTimestamp: 100),
                      "the exact closing Esc timestamp is suppressed")
    }

    func testDismissedAlbumMenuSuppressesEscapeWithinDismissalWindow() async {
        let state = AlbumMenuPresentationState.shared
        state.isOpen = true
        defer { state.isOpen = false }

        state.closeAfterDismissal(at: 42)
        await Task.yield()

        XCTAssertFalse(state.isOpen)
        XCTAssertTrue(state.shouldSuppressEscape(eventTimestamp: 42))
        XCTAssertFalse(state.shouldSuppressEscape(eventTimestamp: 43))
    }

    func testFocusRingUsesOuterInkTokenWithLayoutClearance() {
        XCTAssertEqual(ResonantFocusTokens.ringWidth, 2)
        XCTAssertEqual(ResonantFocusTokens.ringOffset, 2)
        XCTAssertEqual(ResonantFocusTokens.layoutClearance, 4)
        XCTAssertEqual(ResonantColorTokens.focusRing, .ink)
    }
}
