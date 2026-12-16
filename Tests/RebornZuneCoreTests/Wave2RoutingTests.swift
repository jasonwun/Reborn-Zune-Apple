import XCTest
@testable import RebornZuneCore

@MainActor
final class Wave2RoutingTests: XCTestCase {
    private let albums = [
        Album(id: "known-album", title: "Known Album", albumArtist: "Artist", year: nil, tracks: []),
        Album(id: "other-album", title: "Other Album", albumArtist: "Other", year: nil, tracks: []),
    ]

    func testUnknownAlbumAndArtistNeverFallBackToFirstLibraryItem() {
        let library = ResonantLibrary(
            albums: albums,
            artists: [Artist(id: "known-artist", name: "Known Artist", albums: albums)]
        )

        XCTAssertEqual(ResonantDetailRouteResolver.album(
            id: "known-album", resolved: [:], library: library), albums[0])
        XCTAssertNil(ResonantDetailRouteResolver.album(
            id: "missing-album", resolved: [:], library: library))
        XCTAssertNil(ResonantDetailRouteResolver.album(
            id: "", resolved: [:], library: library))
        XCTAssertEqual(ResonantDetailRouteResolver.artist(
            name: "Known Artist", resolved: [:], library: library)?.id, "known-artist")
        XCTAssertNil(ResonantDetailRouteResolver.artist(
            name: "Missing Artist", resolved: [:], library: library))
        XCTAssertNil(ResonantDetailRouteResolver.artist(
            name: "", resolved: [:], library: library))
    }

    func testWhitespaceOnlyDetailRoutesAreRejected() {
        let library = ResonantLibrary(
            albums: albums,
            artists: [Artist(id: "known-artist", name: "Known Artist", albums: albums)]
        )

        XCTAssertNil(ResonantDetailRouteResolver.album(
            id: " \t\n", resolved: [:], library: library))
        XCTAssertNil(ResonantDetailRouteResolver.artist(
            name: " \t\n", resolved: [:], library: library))
    }

    func testPartialAlbumAndArtistNamesDoNotResolve() {
        let library = ResonantLibrary(
            albums: albums,
            artists: [Artist(id: "known-artist", name: "Known Artist", albums: albums)]
        )

        XCTAssertNil(ResonantDetailRouteResolver.album(
            id: "Known", resolved: [:], library: library))
        XCTAssertNil(ResonantDetailRouteResolver.artist(
            name: "Known", resolved: [:], library: library))
    }

    func testAmbiguousExactNamesDoNotResolveToAnArbitraryItem() {
        let duplicateAlbums = [
            Album(id: "album-a", title: "Shared Title", albumArtist: "Artist", year: nil, tracks: []),
            Album(id: "album-b", title: "Shared Title", albumArtist: "Artist", year: nil, tracks: []),
        ]
        let library = ResonantLibrary(
            albums: duplicateAlbums,
            artists: [
                Artist(id: "artist-a", name: "Shared Name", albums: []),
                Artist(id: "artist-b", name: "Shared Name", albums: []),
            ]
        )

        XCTAssertNil(ResonantDetailRouteResolver.album(
            id: "Shared Title", resolved: [:], library: library))
        XCTAssertNil(ResonantDetailRouteResolver.artist(
            name: "Shared Name", resolved: [:], library: library))
    }

    func testGenreRouteIsASearchDetailWithWorkingBackNavigation() {
        let router = ResonantRouter(initial: .search)

        router.go(.genre("Post-Rock"))

        XCTAssertEqual(router.route, .genre("Post-Rock"))
        XCTAssertEqual(router.activePivot, .search)
        XCTAssertEqual(ResonantRouter.parse("genre:Post-Rock"), .genre("Post-Rock"))
        router.back()
        XCTAssertEqual(router.route, .search)
    }

    func testForwardHistoryPairsWithBackAndClearsOnNewNavigation() {
        let router = ResonantRouter(initial: .home)
        router.go(.albums)
        router.go(.album("known-album"))

        router.back()
        XCTAssertEqual(router.route, .albums)
        XCTAssertTrue(router.canGoForward)

        router.forward()
        XCTAssertEqual(router.route, .album("known-album"))
        XCTAssertFalse(router.canGoForward)

        router.back()
        router.go(.artists)
        XCTAssertFalse(router.canGoForward)
        router.forward()
        XCTAssertEqual(router.route, .artists)
    }

    func testNowPlayingHasABackExitEvenWithoutHistory() {
        let router = ResonantRouter(initial: .nowPlaying)

        XCTAssertTrue(router.canGoBack)
        router.back()

        XCTAssertEqual(router.route, .home)
        XCTAssertFalse(router.canGoForward)
    }

    func testHomePanelSurvivesAlbumDetailRoundTrip() {
        let router = ResonantRouter(initial: .home)
        router.homePanorama.updatePanelCount(3)
        router.homePanorama.selectPanel(1)

        router.go(.album("known-album"))
        router.back()

        XCTAssertEqual(router.route, .home)
        XCTAssertEqual(router.homePanorama.index, 1)
    }

    func testHomeFocusRequestsCoverPagerAndReturningFromDetail() {
        let router = ResonantRouter(initial: .home)
        let initial = router.homeFocusRequestID

        router.requestHomeFocus()
        XCTAssertEqual(router.homeFocusRequestID, initial + 1)

        router.go(.album("known-album"))
        router.back()
        XCTAssertEqual(router.route, .home)
        XCTAssertEqual(router.homeFocusRequestID, initial + 2)
    }

    func testAlbumsScrollOffsetSurvivesDetailRoundTrip() {
        let router = ResonantRouter(initial: .albums)
        router.albumsScrollOffset = 120
        router.preserveAlbumsScrollPosition()

        router.go(.album("known-album"))
        router.back()

        XCTAssertEqual(router.route, .albums)
        XCTAssertEqual(router.consumeAlbumsRestorationOffset(), 120)
        XCTAssertNil(router.consumeAlbumsRestorationOffset())
    }

    func testAlbumsSortSurvivesArtistAndBackNavigation() {
        let router = ResonantRouter(initial: .albums)
        router.albumsSort = .artist

        router.go(.album("known-album"))
        router.go(.artist("Artist"))
        router.back()
        router.back()

        XCTAssertEqual(router.route, .albums)
        XCTAssertEqual(router.albumsSort, .artist)
        XCTAssertEqual(router.albumsSort.trackSort, .artist)
    }

    func testSearchShowAllConsumesBackBeforeRouterLeavesSearch() {
        let router = ResonantRouter(initial: .home)
        let search = LibrarySearchController(search: { _ in LibrarySearchResults() })
        router.searchController = search
        router.go(.search)
        search.showAll(.songs)

        XCTAssertTrue(router.canGoBack)
        XCTAssertEqual(router.backLabel, "Search Results")
        router.back()

        XCTAssertEqual(router.route, .search)
        XCTAssertEqual(search.mode, .grouped)
        router.back()
        XCTAssertEqual(router.route, .home)
    }

    func testLibraryStatusNeverLosesPivotChromeOnHomeOrAlbumRoutes() {
        XCTAssertTrue(ResonantChromePolicy.usesSelfContainedChrome(
            route: .home, hasResolvedDetailAlbum: false,
            libraryStatus: nil, needsLibraryFolder: false))
        XCTAssertFalse(ResonantChromePolicy.usesSelfContainedChrome(
            route: .home, hasResolvedDetailAlbum: false,
            libraryStatus: .loading, needsLibraryFolder: false))
        XCTAssertFalse(ResonantChromePolicy.usesSelfContainedChrome(
            route: .home, hasResolvedDetailAlbum: false,
            libraryStatus: nil, needsLibraryFolder: true))
        XCTAssertTrue(ResonantChromePolicy.usesSelfContainedChrome(
            route: .album("known-album"), hasResolvedDetailAlbum: true,
            libraryStatus: nil, needsLibraryFolder: false))
        XCTAssertFalse(ResonantChromePolicy.usesSelfContainedChrome(
            route: .album("known-album"), hasResolvedDetailAlbum: true,
            libraryStatus: .failed(message: "failed"), needsLibraryFolder: false))
    }

    func testOpeningAlbumFromSearchRestoresAllTracksFromLibrary() {
        let (library, candidate) = makeSearchOrGenreAlbumCandidate()

        let opened = ResonantDetailRouteResolver.completeAlbum(
            candidate, resolved: [:], library: library)

        XCTAssertEqual(opened.id, candidate.id)
        XCTAssertEqual(opened.tracks.count, 11)
    }

    func testOpeningAlbumFromGenreRestoresAllTracksFromLibrary() {
        let (library, candidate) = makeSearchOrGenreAlbumCandidate()

        let opened = ResonantDetailRouteResolver.completeAlbum(
            candidate, resolved: [:], library: library)

        XCTAssertEqual(opened.title, "Long Island City")
        XCTAssertEqual(opened.tracks.count, 11)
    }

    func testNotFoundSuppressesOnlyItsDuplicateSharedBackRow() {
        XCTAssertFalse(ResonantChromePolicy.showsSharedBackRow(
            route: .album("missing"),
            hasSelfContainedChrome: false,
            isNotFound: true
        ))
        XCTAssertTrue(ResonantChromePolicy.showsSharedBackRow(
            route: .artist("Artist"),
            hasSelfContainedChrome: false,
            isNotFound: false
        ))
    }

    private func makeSearchOrGenreAlbumCandidate() -> (ResonantLibrary, Album) {
        let tracks = (1...11).map { index in
            Music(
                id: "track-\(index)",
                url: URL(fileURLWithPath: "/tmp/track-\(index).m4a"),
                title: "Track \(index)",
                artist: "Wayne Holloway",
                albumArtist: "Wayne Holloway",
                albumTitle: "Long Island City",
                year: 2024,
                duration: 60,
                artworkData: nil
            )
        }
        let full = Album(
            id: "long-island-city",
            title: "Long Island City",
            albumArtist: "Wayne Holloway",
            year: 2024,
            tracks: tracks
        )
        let candidate = Album(
            id: full.id,
            title: full.title,
            albumArtist: full.albumArtist,
            year: full.year,
            tracks: []
        )
        return (ResonantLibrary(albums: [full], artists: []), candidate)
    }

    func testDetailNavigationRequestIsDiscardedAfterRouteChange() {
        let router = ResonantRouter(initial: .albums)
        let request = router.beginDetailNavigation()

        router.go(.artists)

        XCTAssertFalse(router.isCurrentDetailNavigation(request))
        XCTAssertEqual(router.route, .artists)
    }

    func testNewerDetailNavigationRequestSupersedesOlderRequest() {
        let router = ResonantRouter(initial: .search)
        let older = router.beginDetailNavigation()
        let newer = router.beginDetailNavigation()

        XCTAssertFalse(router.isCurrentDetailNavigation(older))
        XCTAssertTrue(router.isCurrentDetailNavigation(newer))
    }

    func testCurrentDetailNavigationRequestRemainsValidUntilItNavigates() {
        let router = ResonantRouter(initial: .search)
        let request = router.beginDetailNavigation()

        XCTAssertTrue(router.isCurrentDetailNavigation(request))
        router.go(.album("known-album"))
        XCTAssertFalse(router.isCurrentDetailNavigation(request))
    }
}
