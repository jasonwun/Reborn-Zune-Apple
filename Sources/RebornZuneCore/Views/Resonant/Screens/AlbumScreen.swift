import SwiftUI

public struct AlbumScreen: View {
    let album: Album
    let spacing: ResonantSpacing
    let engine: PlaybackEngine
    let onArtist: (String) -> Void
    let playlistActions: PlaylistActions?

    @State private var headerHover = false
    @State private var headerBottom = CGFloat.greatestFiniteMagnitude
    @State private var headerHeight: CGFloat = 0
    @State private var trackInteraction = ResonantTrackInteractionState()
    @FocusState private var focusedTrackID: String?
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
            if ResonantDetailLayout.isHeaderCollapsed(headerBottom: headerBottom) {
                compactHeader
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        heroHeader
                            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { headerHeight = $0 }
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
                                selected: trackInteraction.selectedTrackID == row.track.id,
                                playlistActions: playlistActions,
                                onPlay: {
                                    trackInteraction.handle(.returnKey, trackID: row.track.id)
                                    engine.setQueue(album.tracks, startingAt: row.queueIndex)
                                    engine.play()
                                },
                                onSelect: { trackInteraction.handle(.singleClick, trackID: row.track.id) },
                                onPlayNext: { engine.playNext(row.track) },
                                onPlayLater: { engine.playLater(row.track) }
                            )
                            .id(row.track.id)
                            .focused($focusedTrackID, equals: row.track.id)
                            .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                                moveTrackFocus(from: row.track.id, press: press, proxy: proxy)
                            }
                        }
                    }
                    .padding(ResonantFocusTokens.layoutClearance)
                    .padding(.bottom, 68 * layout.windowScale)
                }
                .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y }) { _, offset in
                    guard headerHeight > 0 else { return }
                    headerBottom = headerHeight - offset
                }
            }
        }
        .padding(.horizontal, spacing.padX)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .task(id: album.id) {
            headerBottom = .greatestFiniteMagnitude
            trackInteraction = ResonantTrackInteractionState()
        }
    }

    private func moveTrackFocus(
        from trackID: String,
        press: KeyPress,
        proxy: ScrollViewProxy
    ) -> KeyPress.Result {
        let ids = album.trackPresentation.map { $0.track.id }
        guard let index = ids.firstIndex(of: trackID) else { return .ignored }
        let offset = press.key == .upArrow ? -1 : 1
        let destination = min(max(0, index + offset), ids.count - 1)
        let id = ids[destination]
        focusedTrackID = id
        trackInteraction.handle(.singleClick, trackID: id)
        proxy.scrollTo(id, anchor: .center)
        return .handled
    }

    private var heroHeader: some View {
        Group {
            if layout.arrangementDriven && windowSize.width < 1000 {
                VStack(alignment: .leading, spacing: 24) {
                    CoverArt(entry: album.coverEntry)
                        .frame(width: 280 * layout.windowScale, height: 280 * layout.windowScale)
                    headerInfo
                }
            } else {
                HStack(alignment: .bottom, spacing: 48) {
                    CoverArt(entry: album.coverEntry)
                        .frame(width: 280 * layout.windowScale, height: 280 * layout.windowScale)
                    headerInfo
                }
            }
        }
        .padding(.top, 12)
        .padding(.bottom, 24)
    }

    private var compactHeader: some View {
        HStack(spacing: 12) {
            CoverArt(entry: album.coverEntry)
                .frame(width: 36, height: 36)
            ResonantText(album.title, style: .title1)
                .lineLimit(1)
                .help(album.title)
            Spacer(minLength: 12)
            ResonantButton("Play", variant: .primary, size: .s) {
                engine.setQueue(album.tracks)
                engine.play()
            }
        }
        .padding(.horizontal, ResonantFocusTokens.layoutClearance)
        .frame(height: ResonantDetailLayout.compactHeaderHeight)
        .background(ResonantColors.paper)
        .overlay(alignment: .bottom) {
            Rectangle().fill(ResonantColors.ink4).frame(height: 1)
        }
        .accessibilityIdentifier("album-compact-header")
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
                ResonantButton("▶ play album", variant: .primary, size: .m) {
                    engine.setQueue(album.tracks)
                    engine.play()
                }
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
