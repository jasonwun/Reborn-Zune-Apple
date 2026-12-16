import XCTest
@testable import RebornZuneCore

@MainActor
final class BrowseDetailSpecAlignmentTests: XCTestCase {
    func testAlbumDetailUsesSquareActionsAndOmitsGenreFromAlbumRows() {
        XCTAssertEqual(AlbumDetailActionLayout.buttonSize(windowWidth: 1440), 44)
        XCTAssertEqual(AlbumDetailActionLayout.buttonSize(windowWidth: 900), 36)
        XCTAssertEqual(AlbumDetailActionLayout.iconSize, 18)
        XCTAssertNil(ResonantTrackRow.Variant.album.trailingMetadata)
        XCTAssertEqual(ResonantTrackRow.Variant.playlist.trailingMetadata, .album)
        XCTAssertEqual(ResonantTrackRow.Variant.artist.trailingMetadata, .album)
    }

    func testArtistsHeaderCountsArtistsWithSingularAndPlural() {
        XCTAssertEqual(MacArtistsPresentation.collectionTitle(artistCount: 1), "COLLECTION · 1 ARTIST")
        XCTAssertEqual(MacArtistsPresentation.collectionTitle(artistCount: 13), "COLLECTION · 13 ARTISTS")
    }

    func testArtistsIndexFindsOnlyAvailableLetterGroups() {
        let artists = [
            Artist(id: "a", name: "Aurelia Moss", albums: []),
            Artist(id: "m", name: "Marisol Vega", albums: []),
            Artist(id: "cjk", name: "林夕岚", albums: []),
        ]

        XCTAssertEqual(MacArtistsPresentation.indexLetters.count, 27)
        XCTAssertEqual(MacArtistsPresentation.indexLetters.last, "#")
        XCTAssertEqual(MacArtistsPresentation.indexLetter(for: "Aurelia Moss"), "A")
        XCTAssertEqual(MacArtistsPresentation.indexLetter(for: "林夕岚"), "#")
        XCTAssertEqual(MacArtistsPresentation.activeIndexLetters(artists: artists), ["A", "M", "#"])
        XCTAssertEqual(MacArtistsPresentation.indexTargetID(for: "M", artists: artists), "m")
        XCTAssertNil(MacArtistsPresentation.indexTargetID(for: "B", artists: artists))
        XCTAssertEqual(MacArtistsPresentation.railWidth, 20)
        XCTAssertEqual(MacArtistsPresentation.railGap, 24)
    }

    func testNotFoundCopyAndCollectionActionAreContextual() {
        XCTAssertEqual(ResonantNotFoundView.Entity.album.eyebrow, "ALBUM · NOT FOUND")
        XCTAssertEqual(ResonantNotFoundView.Entity.artist.headline, "this artist is gone")
        XCTAssertEqual(ResonantNotFoundView.Entity.playlist.collectionTitle, "all playlists")
        XCTAssertEqual(ResonantNotFoundView.Entity.genre.collectionTitle, "all genres")
        XCTAssertEqual(ResonantNotFoundView.librarySourcesTitle, "library sources…")
        XCTAssertEqual(ResonantNotFoundLayout.iconSize, 36)
    }

    func testEmptyPlaylistsHideDuplicateHeaderAndUseDashedPlaceholder() {
        XCTAssertFalse(PlaylistEmptyStateLayout.showsHeader(playlistCount: 0))
        XCTAssertTrue(PlaylistEmptyStateLayout.showsHeader(playlistCount: 1))
        XCTAssertEqual(CoverMosaicLayout.emptyBorderDash, [6, 4])
        XCTAssertEqual(CoverMosaicLayout.emptyBorderColor, .ink3)
        XCTAssertFalse(CoverMosaic(entries: []).isDashedPlaceholder)
        XCTAssertTrue(CoverMosaic(entries: [], isDashedPlaceholder: true).isDashedPlaceholder)
    }

    func testArtistRowsUseSharedLowercaseInitialsAndUpToFourRealCovers() {
        let albums = (0..<6).map { index in
            Album(id: "album-\(index)", title: "Album \(index)", albumArtist: "Marisol Vega", year: nil, tracks: [])
        }
        let artist = Artist(id: "mv", name: "Marisol Vega", albums: albums)

        XCTAssertEqual(ResonantArtistInitials.initials(for: "Marisol Vega"), "mv")
        XCTAssertEqual(ResonantArtistInitials.initials(for: "Tide Caller"), "tc")
        XCTAssertEqual(ResonantArtistInitials.initials(for: "林夕岚"), "林")
        XCTAssertEqual(MacArtistsPresentation.coverAlbums(for: artist).map(\.id), ["album-0", "album-1", "album-2", "album-3"])
        XCTAssertEqual(MacArtistsPresentation.avatarSize, 72)
        XCTAssertEqual(MacArtistsPresentation.coverSize, 56)
        XCTAssertEqual(MacArtistsPresentation.maximumCoverCount, 4)
    }
}
