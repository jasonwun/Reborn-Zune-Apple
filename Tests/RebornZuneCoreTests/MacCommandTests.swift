import CoreGraphics
import XCTest
@testable import RebornZuneCore

@MainActor
final class MacCommandTests: XCTestCase {
    func testPlaybackShortcutDoesNotFireWhileEditingText() {
        let engine = PlaybackEngine()
        let router = ResonantRouter()
        let commands = MacCommandHandler(engine: engine, router: router)
        let url = URL(fileURLWithPath: "/tmp/reborn-zune-tests/text-shortcut.m4a")
        let track = Music(id: "text-shortcut", url: url, title: "Text Shortcut", artist: nil,
                          albumArtist: nil, albumTitle: nil, year: nil, duration: 100, artworkData: nil)
        engine.setQueue([track])
        engine.play()

        commands.perform(.togglePlayPause, source: .shortcut, isTextEditing: true)

        XCTAssertEqual(engine.state, .playing)
        commands.perform(.togglePlayPause, source: .shortcut, isTextEditing: false)
        XCTAssertEqual(engine.state, .paused)
    }

    func testTransportCommandsRouteThroughPublicPlaybackBehavior() {
        let engine = PlaybackEngine()
        let router = ResonantRouter()
        let commands = MacCommandHandler(engine: engine, router: router)
        let tracks = (0..<3).map { index in
            let url = URL(fileURLWithPath: "/tmp/reborn-zune-tests/transport-\(index).m4a")
            return Music(id: "transport-\(index)", url: url, title: "Track \(index)", artist: nil,
                         albumArtist: nil, albumTitle: nil, year: nil, duration: 100, artworkData: nil)
        }
        engine.setQueue(tracks)
        engine.volume = 0.5

        commands.perform(.nextTrack, source: .shortcut, isTextEditing: true)
        XCTAssertEqual(engine.currentItem, tracks[0])
        commands.perform(.nextTrack)
        commands.perform(.previousTrack)
        XCTAssertEqual(engine.currentItem, tracks[0])
        commands.perform(.skipForward)
        commands.perform(.skipBackward)
        commands.perform(.increaseVolume)
        commands.perform(.decreaseVolume)
        commands.perform(.toggleShuffle)
        commands.perform(.setRepeat(.one))

        XCTAssertEqual(engine.currentTime, 0, accuracy: 0.0001)
        XCTAssertEqual(engine.volume, 0.5, accuracy: 0.0001)
        XCTAssertTrue(engine.isShuffling)
        XCTAssertEqual(engine.repeatMode, .one)
    }

    func testNavigationCommandsSelectPivotsNowPlayingAndBack() {
        let router = ResonantRouter()
        let commands = MacCommandHandler(engine: PlaybackEngine(), router: router)
        let expectedRoutes: [(MacCommand, ResonantRouter.Route)] = [
            (.showAlbums, .albums),
            (.showPlaylists, .playlists),
            (.showArtists, .artists),
            (.showSearch, .search),
            (.showHome, .home),
        ]
        for (command, route) in expectedRoutes {
            commands.perform(command)
            XCTAssertEqual(router.route, route)
        }

        commands.perform(.focusSearch)
        XCTAssertEqual(router.searchFocusRequestID, 1)
        commands.perform(.showNowPlaying)
        XCTAssertEqual(router.route, .nowPlaying)
        commands.perform(.back)
        XCTAssertEqual(router.route, .search)
    }

    func testSearchCommandFocusOverridesRestoredResultFocusOnlyWhilePending() {
        XCTAssertTrue(MacSearchFocusPolicy.focusesFieldOnAppear(
            searchFocusRequestID: 1, handledSearchFocusRequestID: 0))
        XCTAssertFalse(MacSearchFocusPolicy.focusesFieldOnAppear(
            searchFocusRequestID: 1, handledSearchFocusRequestID: 1))
        XCTAssertFalse(MacSearchFocusPolicy.focusesFieldOnAppear(
            searchFocusRequestID: 0, handledSearchFocusRequestID: 0))
    }

    func testSearchHeaderPolicyIsStableInGroupedModeAndPreservesShowAllChrome() {
        let topPaddingCases: [(CGFloat, CGFloat)] = [(900, 16), (1120, 24), (1440, 24)]
        for query in ["", "a"] {
            XCTAssertFalse(MacSearchHeaderPolicy.showsHeader(mode: .grouped, query: query))
            XCTAssertFalse(MacSearchHeaderPolicy.showsBackToResults(mode: .grouped))
            for (width, expected) in topPaddingCases {
                XCTAssertEqual(MacSearchHeaderPolicy.topPadding(mode: .grouped, windowWidth: width), expected)
            }
        }

        for mode in [LibrarySearchMode.songs, .artists, .albums] {
            XCTAssertTrue(MacSearchHeaderPolicy.showsHeader(mode: mode, query: "a"))
            XCTAssertTrue(MacSearchHeaderPolicy.showsBackToResults(mode: mode))
            for (width, _) in topPaddingCases {
                XCTAssertEqual(MacSearchHeaderPolicy.topPadding(mode: mode, windowWidth: width), 12)
            }
        }
    }

    func testSearchFocusRequestIsConsumedBeforeDetailRoundTrip() {
        let router = ResonantRouter(initial: .home)
        let controller = LibrarySearchController(search: { _ in LibrarySearchResults() })
        controller.select(albumID: "selected-album")
        router.focusSearch()
        XCTAssertTrue(MacSearchFocusPolicy.focusesFieldOnAppear(
            searchFocusRequestID: router.searchFocusRequestID,
            handledSearchFocusRequestID: router.handledSearchFocusRequestID))

        router.markSearchFocusRequestHandled()
        router.go(.album("selected-album"))
        router.back()

        XCTAssertEqual(router.route, .search)
        XCTAssertEqual(controller.selectedResultID, "album:selected-album")
        XCTAssertFalse(MacSearchFocusPolicy.focusesFieldOnAppear(
            searchFocusRequestID: router.searchFocusRequestID,
            handledSearchFocusRequestID: router.handledSearchFocusRequestID))
    }

    func testFocusingSearchNavigatesAndRequestsFieldFocusEachTime() {
        let router = ResonantRouter()

        router.focusSearch()
        XCTAssertEqual(router.route, .search)
        XCTAssertEqual(router.searchFocusRequestID, 1)

        router.focusSearch()
        XCTAssertEqual(router.route, .search)
        XCTAssertEqual(router.searchFocusRequestID, 2)
    }
}
