import SwiftUI
import SwiftData

enum PlaylistEmptyStateLayout {
    static let contentGap: CGFloat = 40
    static let mosaicSide: CGFloat = 160
    static let copyMaxWidth: CGFloat = 420

    static func showsHeader(playlistCount: Int) -> Bool {
        playlistCount > 0
    }
}

public struct PlaylistsScreen: View {
    let library: ResonantLibrary
    let spacing: ResonantSpacing
    let onOpen: (StoredPlaylist) -> Void
    let onPlay: (StoredPlaylist) -> Void
    let onCreateTapped: () -> Void
    let onRename: (StoredPlaylist) -> Void
    let onDelete: (StoredPlaylist) -> Void
    let resolveTracks: (([String]) async -> [Music])?
    @Query(sort: \StoredPlaylist.createdAt, order: .reverse) var playlists: [StoredPlaylist]
    @Environment(\.resonantLayout) private var layout
    @Environment(\.resonantWindowSize) private var windowSize

    public init(library: ResonantLibrary,
                spacing: ResonantSpacing,
                onOpen: @escaping (StoredPlaylist) -> Void,
                onPlay: @escaping (StoredPlaylist) -> Void,
                onCreateTapped: @escaping () -> Void,
                onRename: @escaping (StoredPlaylist) -> Void = { _ in },
                onDelete: @escaping (StoredPlaylist) -> Void = { _ in },
                resolveTracks: (([String]) async -> [Music])? = nil) {
        self.library = library
        self.spacing = spacing
        self.onOpen = onOpen
        self.onPlay = onPlay
        self.onCreateTapped = onCreateTapped
        self.onRename = onRename
        self.onDelete = onDelete
        self.resolveTracks = resolveTracks
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if PlaylistEmptyStateLayout.showsHeader(playlistCount: playlists.count) {
                HStack(alignment: .center, spacing: 32) {
                    ResonantText("YOUR LISTS · \(playlists.count) TOTAL", style: .labelS, color: ResonantColors.ink2)
                        .lineLimit(1)
                    Spacer(minLength: 32)
                    ResonantButton("+ new playlist", variant: .secondary, size: .m, action: onCreateTapped)
                        .padding(.horizontal, -(ResonantButtonStyle.focusRingOffset + ResonantButtonStyle.focusRingWidth))
                }
                .frame(minHeight: 52)
                .padding(.top, 16)
                .padding(.bottom, windowSize.height <= 600 ? 16 : 24)
            }

            if playlists.isEmpty {
                emptyState
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVGrid(
                            columns: AlbumGridLayout.cardColumns(
                                minimum: AlbumGridLayout.minimumCardWidth,
                                maximum: AlbumGridLayout.maximumCardWidth,
                                spacing: AlbumGridLayout.columnGap
                            ),
                            spacing: AlbumGridLayout.rowGap
                        ) {
                            ForEach(playlists) { playlist in
                                PlaylistTile(playlist: playlist, library: library, onClick: { onOpen(playlist) },
                                             onPlay: { onPlay(playlist) },
                                             onRename: { onRename(playlist) }, onDelete: { onDelete(playlist) },
                                             resolveTracks: resolveTracks,
                                             onFocus: { focused in
                                                 guard focused else { return }
                                                 withAnimation { proxy.scrollTo(playlist.id, anchor: .center) }
                                             })
                                    .id(playlist.id)
                            }
                        }
                        .padding(.top, AlbumGridLayout.focusClearance)
                        .padding(.horizontal, AlbumGridLayout.focusClearance)
                        .padding(.bottom, 68 * layout.windowScale)
                    }
                    .padding(.horizontal, -AlbumGridLayout.focusClearance)
                }
            }
        }
        .padding(.horizontal, ResonantWindowTokens.gutter(windowWidth: windowSize.width))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var emptyState: some View {
        HStack(alignment: .center, spacing: PlaylistEmptyStateLayout.contentGap) {
            CoverMosaic(entries: [], isDashedPlaceholder: true)
                .frame(width: PlaylistEmptyStateLayout.mosaicSide, height: PlaylistEmptyStateLayout.mosaicSide)
            VStack(alignment: .leading, spacing: ResonantSpaceTokens.space4) {
                ResonantText("PLAYLISTS · EMPTY", style: .labelS, color: ResonantColors.ink2)
                ResonantText("no playlists yet", style: .display4)
                ResonantText(
                    "Make a list, then add songs from any album, search result, or the Queue with Add to Playlist.",
                    style: .bodyL,
                    color: ResonantColors.ink2
                )
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: PlaylistEmptyStateLayout.copyMaxWidth, alignment: .leading)
                HStack(spacing: ResonantSpaceTokens.space3) {
                    ResonantButton("+ new playlist", variant: .secondary, size: .m, action: onCreateTapped)
                    ResonantKeycap("⌘N")
                }
            }
            Spacer(minLength: ResonantSpaceTokens.space0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .accessibilityIdentifier("playlists-empty-state")
    }
}

enum PlaylistTrackResolution {
    static func orderedTracks(entryIDs: [String], availableTracks: [Music]) -> [Music] {
        let tracksByID = Dictionary(availableTracks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return entryIDs.compactMap { tracksByID[$0] }
    }

    static func resolvedEntries(
        entries: [StoredPlaylistEntry],
        availableTracks: [Music]
    ) -> [PlaylistResolvedEntry] {
        let tracksByID = Dictionary(availableTracks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return PlaylistEntryOrdering.sorted(entries).compactMap { entry in
            guard let track = tracksByID[entry.resolvedTrackID] else { return nil }
            return PlaylistResolvedEntry(entry: entry, track: track)
        }
    }
}

struct PlaylistTile: View {
    let playlist: StoredPlaylist
    let library: ResonantLibrary
    let onClick: () -> Void
    let onPlay: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void
    let resolveTracks: (([String]) async -> [Music])?
    var onFocus: (Bool) -> Void = { _ in }
    @State private var hover = false
    @State private var focusVisible = false
    @FocusState private var focused: Bool
    @State private var availableTracks: [Music]?
    @Environment(\.modelContext) private var modelContext
    private var store: PlaylistStore { PlaylistStore(modelContext: modelContext) }

    private var entryIDs: [String] {
        store.orderedEntries(for: playlist).map(\.resolvedTrackID)
    }

    private var playlistTracks: [Music] {
        if let availableTracks {
            return PlaylistTrackResolution.orderedTracks(entryIDs: entryIDs, availableTracks: availableTracks)
        }
        return store.resolvedEntries(for: playlist, tracks: library.albums.flatMap(\.tracks)).map(\.track)
    }

    private var coverEntries: [CoverArt.Entry] {
        let sourceAlbums = availableTracks.map { LibraryGrouping.albums(from: $0) } ?? library.albums
        return PlaylistArtwork.entries(tracks: playlistTracks, albums: sourceAlbums)
    }

    private var subtitle: String {
        let tracks = playlistTracks
        let count = tracks.count
        let totalSeconds = tracks.reduce(0) { $0 + $1.duration }
        let hours = ResonantSynth.runtime(seconds: totalSeconds)
        return "\(count) \(count == 1 ? "TRACK" : "TRACKS") · \(hours)"
    }

    var body: some View {
        Button(action: onClick) {
            VStack(alignment: .leading, spacing: 14) {
                ZStack(alignment: .bottomTrailing) {
                    CoverMosaic(entries: coverEntries)
                    if hover {
                        ResonantPlayDisc(title: "Play \(playlist.name)", action: onPlay)
                            .padding(12)
                    }
                }
                .resonantFocusRing(visible: focusVisible)
                VStack(alignment: .leading, spacing: 4) {
                    ResonantText(playlist.name, style: .title1, color: hover ? ResonantColors.accent : ResonantColors.ink)
                        .lineLimit(1)
                        .help(playlist.name)
                    ResonantText(subtitle, style: .labelS, color: ResonantColors.ink2)
                        .lineLimit(1)
                }
            }
            .contentShape(Rectangle())
            .offset(y: hover ? -3 : 0)
            .animation(.timingCurve(0.22, 0.61, 0.36, 1, duration: 0.28), value: hover)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onChange(of: focused) { _, newValue in
            focusVisible = newValue
            onFocus(newValue)
        }
        .resonantKeyboardActivation(action: onClick)
        .onKeyPress { _ in
            focusVisible = focused
            return .ignored
        }
        .simultaneousGesture(TapGesture().onEnded { focusVisible = false })
        .contextMenu {
            Button("Rename…", action: onRename)
            Button("Delete Playlist…", role: .destructive, action: onDelete)
        }
        .task(id: entryIDs) {
            guard let resolveTracks else { return }
            availableTracks = await resolveTracks(entryIDs)
        }
    }
}
