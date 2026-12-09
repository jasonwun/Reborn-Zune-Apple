import SwiftUI
import SwiftData

public struct PlaylistsScreen: View {
    let library: ResonantLibrary
    let spacing: ResonantSpacing
    let onOpen: (StoredPlaylist) -> Void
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
                onCreateTapped: @escaping () -> Void,
                onRename: @escaping (StoredPlaylist) -> Void = { _ in },
                onDelete: @escaping (StoredPlaylist) -> Void = { _ in },
                resolveTracks: (([String]) async -> [Music])? = nil) {
        self.library = library
        self.spacing = spacing
        self.onOpen = onOpen
        self.onCreateTapped = onCreateTapped
        self.onRename = onRename
        self.onDelete = onDelete
        self.resolveTracks = resolveTracks
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 0) {
                    ResonantText("YOUR LISTS · \(playlists.count) TOTAL", style: .labelS, color: ResonantColors.ink2)
                        .padding(.leading, 12)
                        .padding(.bottom, 12)
                    ResonantText("playlists", style: .pageTitle(for: windowSize))
                        .lineLimit(1)
                        .offset(x: -4)
                }
                Spacer(minLength: 32)
                Button("+ new playlist", action: onCreateTapped)
                    .buttonStyle(.resonant(.secondary, size: .m))
            }
            .padding(.top, 12)
            .padding(.bottom, 28)

            ScrollView {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 200 * layout.windowScale), spacing: spacing.gap)],
                    spacing: 48
                ) {
                    ForEach(playlists) { playlist in
                        PlaylistTile(playlist: playlist, library: library, onClick: { onOpen(playlist) },
                                     onRename: { onRename(playlist) }, onDelete: { onDelete(playlist) },
                                     resolveTracks: resolveTracks)
                    }
                }
                .padding(.top, 4)
                .padding(.horizontal, 8)
                .padding(.bottom, 68 * layout.windowScale)
            }
        }
        .padding(.top, 8)
        .padding(.horizontal, spacing.padX)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

struct PlaylistTile: View {
    let playlist: StoredPlaylist
    let library: ResonantLibrary
    let onClick: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void
    let resolveTracks: (([String]) async -> [Music])?
    @State private var hover = false
    @State private var availableTracks: [Music]?
    @Environment(\.modelContext) private var modelContext
    private var store: PlaylistStore { PlaylistStore(modelContext: modelContext) }

    private var entryIDs: [String] {
        store.orderedEntries(for: playlist).map(\.resolvedTrackID)
    }

    private var coverEntries: [CoverArt.Entry] {
        let sourceAlbums = availableTracks.map { LibraryGrouping.albums(from: $0) } ?? library.albums
        let albums = store.orderedEntries(for: playlist)
            .compactMap { entry -> Album? in
                sourceAlbums.first { $0.tracks.contains { $0.id == entry.resolvedTrackID } }
            }
        let uniqued = Array(NSOrderedSet(array: albums.map { $0.id })) as? [String] ?? []
        let resolved = uniqued.compactMap { id in sourceAlbums.first { $0.id == id } }
        let backfill = sourceAlbums.prefix(4)
        return Array((resolved + backfill).prefix(4).map { $0.coverEntry })
    }

    private var subtitle: String {
        let tracks = availableTracks ?? store
            .resolvedEntries(for: playlist, tracks: library.albums.flatMap(\.tracks)).map(\.track)
        let count = tracks.count
        let totalSeconds = tracks.reduce(0) { $0 + $1.duration }
        let hours = ResonantSynth.runtime(seconds: totalSeconds)
        return "\(count) tracks · \(hours)"
    }

    var body: some View {
        Button(action: onClick) {
            VStack(alignment: .leading, spacing: 14) {
                ZStack(alignment: .bottomTrailing) {
                    CoverMosaic(entries: coverEntries)
                        .aspectRatio(1, contentMode: .fit)
                    if hover {
                        Circle()
                            .fill(ResonantColors.accent)
                            .frame(width: 36, height: 36)
                            .overlay(
                                Image(systemName: "play.fill")
                                    .foregroundColor(ResonantColors.onAccent)
                                    .font(.system(size: 12))
                            )
                            .padding(10)
                            .shadow(color: .black.opacity(0.25), radius: 6, x: 0, y: 6)
                    }
                }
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
