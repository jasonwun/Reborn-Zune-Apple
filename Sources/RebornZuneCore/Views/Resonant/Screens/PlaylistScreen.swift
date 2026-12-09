import SwiftUI
import SwiftData

public struct PlaylistScreen: View {
    let playlist: StoredPlaylist
    let library: ResonantLibrary
    let spacing: ResonantSpacing
    let engine: PlaybackEngine
    let playlistActions: PlaylistActions?
    let onAddTracks: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void
    let onRemoveEntry: (StoredPlaylist, StoredPlaylistEntry) -> Void
    let onMoveEntry: (StoredPlaylist, StoredPlaylistEntry, Int) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.resonantLayout) private var layout
    @Environment(\.resonantWindowSize) private var windowSize

    public init(playlist: StoredPlaylist,
                library: ResonantLibrary,
                spacing: ResonantSpacing,
                engine: PlaybackEngine,
                playlistActions: PlaylistActions? = nil,
                onAddTracks: @escaping () -> Void = {},
                onRename: @escaping () -> Void = {},
                onDelete: @escaping () -> Void = {},
                onRemoveEntry: @escaping (StoredPlaylist, StoredPlaylistEntry) -> Void = { _, _ in },
                onMoveEntry: @escaping (StoredPlaylist, StoredPlaylistEntry, Int) -> Void = { _, _, _ in }) {
        self.playlist = playlist
        self.library = library
        self.spacing = spacing
        self.engine = engine
        self.playlistActions = playlistActions
        self.onAddTracks = onAddTracks
        self.onRename = onRename
        self.onDelete = onDelete
        self.onRemoveEntry = onRemoveEntry
        self.onMoveEntry = onMoveEntry
    }

    private var store: PlaylistStore { PlaylistStore(modelContext: modelContext) }
    private var libraryTracks: [Music] { library.albums.flatMap(\.tracks) }
    private var resolvedEntries: [PlaylistResolvedEntry] {
        store.resolvedEntries(for: playlist, tracks: libraryTracks)
    }
    private var resolvedTracks: [Music] { resolvedEntries.map(\.track) }

    private var coverEntries: [CoverArt.Entry] {
        let uniqueAlbumIDs = NSMutableOrderedSet()
        for track in resolvedTracks {
            if let album = library.albums.first(where: { $0.tracks.contains { $0.id == track.id } }) {
                uniqueAlbumIDs.add(album.id)
            }
        }
        let resolved = (uniqueAlbumIDs.array as? [String] ?? []).compactMap { id in
            library.albums.first { $0.id == id }
        }
        let backfill = library.albums.prefix(4)
        return Array((resolved + backfill).prefix(4)).map { $0.coverEntry }
    }

    private var totalRuntime: String {
        ResonantSynth.runtime(seconds: resolvedTracks.reduce(0) { $0 + $1.duration })
    }

    private var artistSummary: String {
        let uniqueArtists = NSMutableOrderedSet()
        for track in resolvedTracks.prefix(8) {
            if let artist = track.albumArtist ?? track.artist { uniqueArtists.add(artist) }
        }
        let names = (uniqueArtists.array as? [String] ?? []).prefix(3).joined(separator: " · ")
        return names.isEmpty ? "" : "Tracks from \(names)…"
    }

    private var emptyInstructions: String {
        "Use + add tracks to choose songs from your Library. You can also add tracks from album and track menus."
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 48) {
                CoverMosaic(entries: coverEntries)
                    .frame(width: 240, height: 240)
                VStack(alignment: .leading, spacing: 0) {
                    ResonantText("PLAYLIST · \(resolvedTracks.count) TRACKS · \(totalRuntime)", style: .labelS, color: ResonantColors.ink2)
                        .padding(.bottom, 14)
                    ResonantText(playlist.name, style: .detailTitle(for: windowSize))
                        .lineLimit(2)
                        .help(playlist.name)
                    ResonantText(resolvedTracks.isEmpty
                         ? "Empty list — start by adding tracks from any album."
                         : artistSummary,
                         style: .title1,
                         color: ResonantColors.ink2)
                        .padding(.top, 8)
                    HStack(spacing: 12) {
                        Button("▶ play list") {
                            guard !resolvedTracks.isEmpty else { return }
                            engine.setQueue(resolvedTracks)
                            engine.play()
                        }
                        .buttonStyle(.resonant(.primary, size: .m))
                        .disabled(resolvedTracks.isEmpty)
                        .accessibilityIdentifier("playlist-play-button")
                        Button("+ add tracks", action: onAddTracks)
                            .buttonStyle(.resonant(.secondary, size: .m))
                            .accessibilityIdentifier("playlist-add-tracks-button")
                        if playlistActions != nil {
                            Menu { managementMenuItems } label: {
                                ResonantText("··· more", style: .labelS, color: ResonantColors.ink2)
                            }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .accessibilityIdentifier("playlist-more-menu")
                        }
                    }
                    .padding(.top, 22)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 12)
            .padding(.bottom, 20)
            .contextMenu { managementMenuItems }

            if resolvedTracks.isEmpty {
                ScrollView { emptyState }
            } else {
                List {
                    ForEach(Array(resolvedEntries.enumerated()), id: \.element.id) { index, resolved in
                        ResonantTrackRow(
                            variant: .playlist,
                            number: index + 1,
                            track: resolved.track,
                            coverEntry: library.albums.first(where: { $0.tracks.contains(where: { $0.id == resolved.track.id }) })?.coverEntry,
                            playing: engine.currentItem?.id == resolved.track.id,
                            playlistActions: playlistActions,
                            onPlay: {
                                engine.setQueue(resolvedTracks, startingAt: index)
                                engine.play()
                            },
                            onPlayNext: { engine.playNext(resolved.track) },
                            onPlayLater: { engine.playLater(resolved.track) },
                            onRemove: { onRemoveEntry(playlist, resolved.entry) }
                        )
                        .accessibilityIdentifier("playlist-entry-\(resolved.id.uuidString)")
                    }
                    .onMove(perform: moveEntries)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .padding(.top, 8)
                .padding(.bottom, 68 * layout.windowScale)
            }
        }
        .padding(.top, 8)
        .padding(.horizontal, spacing.padX)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var managementMenuItems: some View {
        QueueActionButtons(
            onPlayNext: { engine.playNext(resolvedTracks) },
            onPlayLater: { engine.playLater(resolvedTracks) })
            .disabled(resolvedTracks.isEmpty)
        if playlistActions != nil { Divider() }
        if let playlistActions {
            AddToPlaylistMenu(actions: playlistActions, tracks: resolvedTracks)
                .disabled(resolvedTracks.isEmpty)
            Divider()
            Button("Rename…", action: onRename)
            Button("Delete Playlist…", role: .destructive, action: onDelete)
        }
    }

    private func moveEntries(from sources: IndexSet, to destination: Int) {
        guard let source = sources.first, sources.count == 1 else { return }
        let entries = resolvedEntries
        guard entries.indices.contains(source) else { return }
        let finalDestination = source < destination ? destination - 1 : destination
        onMoveEntry(playlist, entries[source].entry, finalDestination)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 16) {
            ResonantText("00 TRACKS", style: .labelS, color: ResonantColors.accent)
            ResonantText("Nothing here yet.", style: .display3, color: ResonantColors.ink2)
            ResonantText(emptyInstructions, style: .body, color: ResonantColors.ink2)
                .frame(maxWidth: 540, alignment: .leading)
        }
        .padding(.top, 32)
        .frame(maxWidth: 640, alignment: .leading)
    }
}
