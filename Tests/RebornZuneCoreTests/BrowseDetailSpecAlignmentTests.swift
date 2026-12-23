import XCTest
@testable import RebornZuneCore

@MainActor
final class BrowseDetailSpecAlignmentTests: XCTestCase {
    func testAlbumDetailUsesResponsiveTextActionsAndOmitsGenreFromAlbumRows() {
        XCTAssertEqual(AlbumDetailActionLayout.buttonSize(windowSize: CGSize(width: 1440, height: 900)), 44)
        XCTAssertEqual(AlbumDetailActionLayout.buttonSize(windowSize: CGSize(width: 1440, height: 700)), 36)
        XCTAssertEqual(AlbumDetailActionLayout.buttonSize(windowSize: CGSize(width: 1280, height: 799)), 36)
        XCTAssertEqual(AlbumDetailActionLayout.buttonSize(windowSize: CGSize(width: 1100, height: 700)), 36)
        XCTAssertEqual(AlbumDetailActionLayout.buttonSize(windowSize: CGSize(width: 900, height: 600)), 36)
        XCTAssertEqual(AlbumDetailActionLayout.secondaryFontSize(windowWidth: 1440), 21)
        XCTAssertEqual(AlbumDetailActionLayout.secondaryFontSize(windowWidth: 1100), 19)
        XCTAssertEqual(AlbumDetailActionLayout.secondaryFontSize(windowWidth: 900), 19)
        XCTAssertEqual(AlbumDetailActionLayout.iconSize, 18)
        XCTAssertNil(ResonantTrackRow.Variant.album.trailingMetadata)
        XCTAssertEqual(ResonantTrackRow.Variant.playlist.trailingMetadata, .album)
        XCTAssertEqual(ResonantTrackRow.Variant.artist.trailingMetadata, .album)
    }

    func testAlbumRowsUseCollectionActionsWithoutPlaylistRemoval() {
        XCTAssertEqual(ResonantTrackRow.Variant.album.rowHeight(windowWidth: 900), 56)
        XCTAssertEqual(
            ResonantTrackRow.accessibilityHint(for: .album, hasPlayAction: true, disabled: false),
            "Return to play. Shift F10 for song options.")

        let track = Music(
            id: "track", url: URL(fileURLWithPath: "/tmp/missing.m4a"), title: "Missing",
            artist: "Artist", albumArtist: "Artist", albumTitle: "Album", year: nil,
            duration: 60, artworkData: nil)
        let row = ResonantTrackRow(
            variant: .album,
            track: track,
            disabled: true,
            playlistActions: PlaylistActions(playlists: [], onAdd: { _, _ in }, onNew: { _ in }),
            onPlay: {},
            onOpenArtist: {})

        let entries = row.contextMenuEntries.filter { !$0.isDivider }
        XCTAssertEqual(entries.map(\.title), [
            "Play Now", "Play Next", "Add to Queue", "Add to Playlist", "Go to Artist"
        ])
        XCTAssertFalse(entries[0].isEnabled)
        XCTAssertFalse(entries[1].isEnabled)
        XCTAssertFalse(entries[2].isEnabled)
        XCTAssertTrue(entries[3].isEnabled)
        XCTAssertTrue(entries[4].isEnabled)
    }

    func testAlbumTrackArtistNavigationUsesTrackCreditWithSafeFallbacks() {
        let track = Music(
            id: "track", url: URL(fileURLWithPath: "/tmp/track.m4a"), title: "Track",
            artist: "Track Artist", albumArtist: "Various Artists", albumTitle: "Compilation",
            year: nil, duration: 60, artworkData: nil)
        let album = Album(
            id: "compilation", title: "Compilation", albumArtist: "Various Artists",
            year: nil, tracks: [track])

        XCTAssertEqual(album.albumArtist, "Various Artists")
        XCTAssertEqual(AlbumArtistNavigation.trackArtist(for: track), "Track Artist")
        XCTAssertEqual(AlbumArtistNavigation.trackArtist(for: Music(
            id: "fallback", url: URL(fileURLWithPath: "/tmp/fallback.m4a"), title: "Fallback",
            artist: nil, albumArtist: "Album Artist", albumTitle: "Album", year: nil,
            duration: 60, artworkData: nil)), "Album Artist")
        XCTAssertNil(AlbumArtistNavigation.trackArtist(for: Music(
            id: "unavailable", url: URL(fileURLWithPath: "/tmp/unavailable.m4a"), title: "Unavailable",
            artist: nil, albumArtist: nil, albumTitle: "Album", year: nil,
            duration: 60, artworkData: nil)))
    }

    func testAlbumTrackTitlesUseTitleOneWithoutChangingArtistOrPlaylistRows() {
        XCTAssertEqual(CollectionTrackRowLayout.albumTitleSize, 24)
        XCTAssertEqual(CollectionTrackRowLayout.albumTitleLineHeight, 26)
        XCTAssertEqual(CollectionTrackRowLayout.titleSize, 22)
        XCTAssertEqual(CollectionTrackRowLayout.titleLineHeight, 25)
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
