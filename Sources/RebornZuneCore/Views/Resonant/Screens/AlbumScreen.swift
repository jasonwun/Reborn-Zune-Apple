import SwiftUI

public struct AlbumScreen: View {
    let album: Album
    let spacing: ResonantSpacing
    let engine: PlaybackEngine
    let onArtist: (String) -> Void
    let playlistActions: PlaylistActions?

    @State private var headerHover = false
    @Environment(\.resonantLayout) private var layout
    @Environment(\.resonantWindowSize) private var windowSize

    public init(album: Album, spacing: ResonantSpacing,
                engine: PlaybackEngine,
                onArtist: @escaping (String) -> Void,
                playlistActions: PlaylistActions? = nil) {
        self.album = album
        self.spacing = spacing
        self.engine = engine
        self.onArtist = onArtist
        self.playlistActions = playlistActions
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if layout.arrangementDriven && windowSize.width < 1000 {
                VStack(alignment: .leading, spacing: 24) {
                    CoverArt(entry: album.coverEntry)
                        .frame(width: 280 * layout.windowScale, height: 280 * layout.windowScale)
                    headerInfo
                }
                .padding(.top, 12)
                .padding(.bottom, 24)
            } else {
                HStack(alignment: .bottom, spacing: 48) {
                    CoverArt(entry: album.coverEntry)
                        .frame(width: 280 * layout.windowScale, height: 280 * layout.windowScale)
                    headerInfo
                }
                .padding(.top, 12)
                .padding(.bottom, 24)
            }

            ScrollView {
                LazyVStack(spacing: 0) {
                    Rectangle()
                        .fill(ResonantColors.ink4)
                        .frame(height: 0.5)
                    ForEach(album.trackPresentation) { (row: AlbumTrackPresentation) in
                        if let heading = row.discHeading {
                            ResonantText(heading, style: .labelS, color: ResonantColors.ink2)
                                .padding(.top, 24)
                                .padding(.bottom, 8)
                        }
                        ResonantTrackRow(
                            variant: .album,
                            number: row.displayNumber,
                            track: row.track,
                            playing: engine.currentItem?.id == row.track.id,
                            playlistActions: playlistActions,
                            onPlay: {
                                engine.setQueue(album.tracks, startingAt: row.queueIndex)
                                engine.play()
                            },
                            onPlayNext: { engine.playNext(row.track) },
                            onPlayLater: { engine.playLater(row.track) }
                        )
                    }
                }
                .padding(.top, 8)
                .padding(.bottom, 68 * layout.windowScale)
            }
        }
        .padding(.top, 8)
        .padding(.horizontal, spacing.padX)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var headerInfo: some View {
        VStack(alignment: .leading, spacing: 0) {
            ResonantText(
                ["ALBUM", album.year.map(String.init), album.genre]
                    .compactMap { $0 }.joined(separator: " · "),
                style: .labelS,
                color: ResonantColors.ink2
            )
            .padding(.bottom, 14)

            ResonantText(album.title, style: .detailTitle(for: windowSize))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .help(album.title)

            Button {
                onArtist(album.albumArtist)
            } label: {
                ResonantText(album.albumArtist, style: .display5, color: ResonantColors.ink2)
                    .lineLimit(1)
                    .padding(.top, 8)
            }
            .buttonStyle(.plain)

            HStack(spacing: 12) {
                Button("▶ play album") {
                    engine.setQueue(album.tracks)
                    engine.play()
                }
                .buttonStyle(.resonant(.primary, size: .m))
                if let playlistActions {
                    AddToPlaylistMenu(actions: playlistActions, tracks: album.tracks)
                        .menuStyle(.borderlessButton)
                    TrackPlaylistMenu(
                        actions: playlistActions, tracks: album.tracks, hover: headerHover,
                        onPlayNext: { engine.playNext(album.tracks) },
                        onPlayLater: { engine.playLater(album.tracks) })
                }
                ResonantText("\(album.tracks.count) TRACKS · \(album.resonantRuntime)", style: .labelS, color: ResonantColors.ink2)
                    .padding(.leading, 16)
            }
            .padding(.top, 22)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onHover { headerHover = $0 }
        .contextMenu {
            QueueActionButtons(
                onPlayNext: { engine.playNext(album.tracks) },
                onPlayLater: { engine.playLater(album.tracks) })
            if playlistActions != nil { Divider() }
            if let playlistActions {
                AddToPlaylistMenu(actions: playlistActions, tracks: album.tracks)
            }
        }
    }
}
