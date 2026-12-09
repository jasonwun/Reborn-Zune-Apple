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
}
