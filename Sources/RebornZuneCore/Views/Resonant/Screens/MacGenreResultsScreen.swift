import SwiftUI

public enum MacGenreResultsLayout {
    public static let headerBottom: CGFloat = 16
    public static let scrollBottomInset: CGFloat = 24

    public static func gutter(windowWidth: CGFloat) -> CGFloat {
        ResonantWindowTokens.gutter(windowWidth: windowWidth)
    }

    public static func columnCount(windowWidth: CGFloat) -> Int {
        windowWidth < 1000 ? 4 : AlbumGridLayout.columnCount(windowWidth: windowWidth)
    }

    public static func cardWidth(windowWidth: CGFloat) -> CGFloat {
        let count = columnCount(windowWidth: windowWidth)
        return (AlbumGridLayout.gridWidth(windowWidth: windowWidth)
            - CGFloat(count - 1) * AlbumGridLayout.columnGap) / CGFloat(count)
    }

    public static func cardColumns(windowWidth: CGFloat) -> [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: AlbumGridLayout.columnGap, alignment: .top),
            count: columnCount(windowWidth: windowWidth)
        )
    }
}

struct MacGenreResultsScreen: View {
    let genre: String
    let client: LibrarySearchClient
    let engine: PlaybackEngine
    let spacing: ResonantSpacing
    let playlistActions: PlaylistActions
    let committedRevision: Int
    let onBack: () -> Void
    let onOpenAlbum: (Album) -> Void
    let onPlayAlbum: (Album) -> Void

    @State private var results: LibrarySearchResults?
    @State private var failure: String?
    @State private var artwork: [UUID: Data] = [:]
    @State private var selectedTrackID: String?
    @Environment(\.resonantWindowSize) private var windowSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ResonantBackRow(
                destination: "search",
                action: onBack,
                accessibilityIdentifier: "genre-back-button",
                trailingText: "GENRE · \(results?.songs.count ?? 0) TRACKS · \(results?.albums.count ?? 0) ALBUMS"
            )
            .padding(.horizontal, -MacGenreResultsLayout.gutter(windowWidth: windowSize.width))
            HStack(alignment: .bottom) {
                ResonantText(genre, style: .pageTitle(for: windowSize))
                    .lineLimit(1)
                    .help(genre)
                Spacer(minLength: ResonantSpaceTokens.space5)
                ResonantButton("▶ play genre", variant: .primary, size: .m, action: playGenre)
                    .disabled(results?.songs.isEmpty != false)
                    .accessibilityIdentifier("genre-play-button")
            }
            .padding(.top, ResonantSpaceTokens.space3)
            .padding(.bottom, MacGenreResultsLayout.headerBottom)

            if let failure {
                VStack(alignment: .leading, spacing: ResonantSpaceTokens.space4) {
                    ResonantText("Genre unavailable", style: .display4)
                    ResonantText(failure, style: .bodyL, color: ResonantColors.ink2)
                    ResonantButton("Retry", variant: .secondary, size: .m) {
                        Task { await load() }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else if let results {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: windowSize.width < 1000 ? 20 : ResonantSpaceTokens.space6) {
                        if !results.albums.isEmpty {
                            ResonantText("ALBUMS", style: .labelM, color: ResonantColors.ink2)
                            LazyVGrid(
                                columns: MacGenreResultsLayout.cardColumns(windowWidth: windowSize.width),
                                spacing: MacSearchGridLayout.rowGap
                            ) {
                                ForEach(results.albums) { album in
                                    GenreAlbumCard(
                                        album: album,
                                        artwork: album.artworkTrackID.flatMap { artwork[$0] },
                                        onPlay: { onPlayAlbum(albumModel(album)) },
                                        onOpen: { onOpenAlbum(albumModel(album)) }
                                    )
                                    .task(id: album.artworkTrackID) {
                                        if let id = album.artworkTrackID { await loadArtwork(id) }
                                    }
                                    .accessibilityIdentifier("genre-album-\(album.id)")
                                }
                            }
                        }
                        if !results.songs.isEmpty {
                            ResonantText("TRACKS", style: .labelM, color: ResonantColors.ink2)
                            ForEach(Array(results.songs.enumerated()), id: \.element.id) { index, song in
                                ResonantTrackRow(
                                    variant: .search,
                                    track: music(song),
                                    playing: engine.currentItem?.id == song.id.uuidString,
                                    selected: selectedTrackID == song.id.uuidString,
                                    playlistActions: playlistActions,
                                    onPlay: { play(song, at: index) },
                                    onSelect: { selectedTrackID = song.id.uuidString },
                                    onPlayNext: { engine.playNext(music(song)) },
                                    onPlayLater: { engine.playLater(music(song)) }
                                )
                                .task(id: song.id) { await loadArtwork(song.id) }
                                .accessibilityIdentifier("genre-track-\(song.id.uuidString)")
                            }
                        }
                        if results.isEmpty {
                            ResonantText("No tracks in this genre", style: .display4)
                            ResonantText("The genre may have changed after your latest Library scan.", style: .bodyL, color: ResonantColors.ink2)
                        }
                    }
                    .padding(.horizontal, ResonantFocusTokens.layoutClearance)
                    .padding(.bottom, MacGenreResultsLayout.scrollBottomInset)
                }
            } else {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.top, ResonantSpaceTokens.space2)
        .padding(.horizontal, MacGenreResultsLayout.gutter(windowWidth: windowSize.width))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .task(id: "\(genre)-\(committedRevision)") { await load() }
        .accessibilityIdentifier("genre-results-screen")
    }

    private func load() async {
        failure = nil
        do {
            results = try await client.genreResults(genre)
        } catch is CancellationError {
        } catch {
            failure = error.localizedDescription
        }
    }

    private func playGenre() {
        guard let results, !results.songs.isEmpty else { return }
        Task {
            let tracks = await client.music(results.songs)
            guard tracks.count == results.songs.count else { return }
            engine.setQueue(tracks)
            engine.play()
        }
    }

    private func play(_ song: TrackSnapshot, at index: Int) {
        guard let results else { return }
        Task {
            let tracks = await client.music(results.songs)
            guard tracks.count == results.songs.count else { return }
            engine.setQueue(tracks, startingAt: index)
            engine.play()
        }
    }

    private func music(_ song: TrackSnapshot) -> Music {
        Music(
            id: song.id.uuidString,
            url: URL(fileURLWithPath: song.path),
            title: song.title,
            artist: song.artist,
            albumArtist: song.albumArtist,
            albumTitle: song.albumTitle,
            year: song.year,
            trackNumber: song.trackNumber,
            discNumber: song.discNumber,
            genre: song.genre,
            duration: song.duration,
            artworkData: artwork[song.id]
        )
    }

    private func albumModel(_ result: LibrarySearchAlbum) -> Album {
        Album(
            id: result.id,
            title: result.title,
            albumArtist: result.albumArtist,
            year: result.year,
            tracks: []
        )
    }

    private func loadArtwork(_ id: UUID) async {
        guard artwork[id] == nil else { return }
        let loaded = await client.artwork([id])
        if let data = loaded[id] { artwork[id] = data }
    }
}


private struct GenreAlbumCard: View {
    let album: LibrarySearchAlbum
    let artwork: Data?
    let onPlay: () -> Void
    let onOpen: () -> Void
    @FocusState private var focused: Bool
    @State private var focusVisible = false

    var body: some View {
        SearchAlbumCard(
            album: album,
            artwork: artwork,
            titleStyle: .title1,
            compactMetadata: false,
            isSelected: false,
            isFocusVisible: focusVisible,
            onPlay: onPlay,
            onOpen: onOpen
        )
        .resonantFocusable(focused: $focused, focusVisible: $focusVisible)
        .resonantKeyboardActivation(action: onOpen)
    }
}
