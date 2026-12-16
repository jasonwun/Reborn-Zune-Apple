import SwiftUI

public enum AlbumDetailActionLayout {
    public static let iconSize: CGFloat = 18

    public static func buttonSize(windowWidth: CGFloat) -> CGFloat {
        windowWidth < 1000 ? 36 : 44
    }
}

public struct AlbumScreen: View {
    let album: Album
    let spacing: ResonantSpacing
    let engine: PlaybackEngine
    let router: ResonantRouter
    let onBack: () -> Void
    let onArtist: (String) -> Void
    let playlistActions: PlaylistActions?

    @State private var headerBottom = CGFloat.greatestFiniteMagnitude
    @State private var headerHeight: CGFloat = 0
    @State private var trackInteraction = ResonantTrackInteractionState()
    @FocusState private var focusedTrackID: String?
    @Environment(\.resonantWindowSize) private var windowSize

    public init(album: Album, spacing: ResonantSpacing,
                engine: PlaybackEngine,
                router: ResonantRouter,
                onBack: @escaping () -> Void,
                onArtist: @escaping (String) -> Void,
                playlistActions: PlaylistActions? = nil) {
        self.album = album
        self.spacing = spacing
        self.engine = engine
        self.router = router
        self.onBack = onBack
        self.onArtist = onArtist
        self.playlistActions = playlistActions
    }

    private var metrics: HomeHeroMetrics { HomeHeroMetrics(windowSize: windowSize) }
    private var gutter: CGFloat { metrics.gutter }

    public var body: some View {
        GeometryReader { proxy in
            albumBody
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
    }

    private var albumBody: some View {
        ZStack(alignment: .topLeading) {
            ResonantColors.paper
            HomeHeroBackground(
                album: album, relativePosition: 0,
                reduceMotion: true, detail: true)
            HomeHeroShade(detail: true)
            VStack(alignment: .leading, spacing: 0) {
                PivotNav(router: router, spacing: spacing)
                ResonantBackRow(destination: router.backLabel?.lowercased() ?? "albums", action: onBack)
                if ResonantDetailLayout.isHeaderCollapsed(headerBottom: headerBottom) {
                    compactHeader
                }
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            heroHeader
                                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { headerHeight = $0 }
                            ForEach(album.trackPresentation) { (row: AlbumTrackPresentation) in
                                if let heading = row.discHeading {
                                    ResonantText(heading, style: .labelS, color: ResonantColors.ink.opacity(0.72))
                                        .padding(.top, 24)
                                        .padding(.bottom, 8)
                                }
                                ResonantTrackRow(
                                    variant: .album,
                                    palette: .onArt,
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
                        .frame(width: max(0, windowSize.width - gutter * 2), alignment: .leading)
                        .padding(.horizontal, gutter)
                        .padding(.bottom, 24)
                    }
                    .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y }) { _, offset in
                        guard headerHeight > 0 else { return }
                        headerBottom = headerHeight - offset
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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
        HStack(alignment: ResonantDetailLayout.alignsHeroActionsWithCoverBottom(
            compact: metrics.compact, titleLineCount: titleLayout.lines.count) ? .bottom : .top,
               spacing: metrics.compact ? 24 : 32) {
            CoverArt(entry: album.coverEntry)
                .frame(width: metrics.detailCoverSize, height: metrics.detailCoverSize)
            headerInfo
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: metrics.detailCoverSize,
                       alignment: .topLeading)
        }
        .padding(.top, metrics.compact ? 12 : 20)
        .padding(.bottom, metrics.compact ? 8 : 28)
        .accessibilityIdentifier("album-hero-header")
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
        .padding(.horizontal, gutter)
        .frame(height: ResonantDetailLayout.compactHeaderHeight)
        .background(ResonantColors.paper.opacity(0.9))
        .overlay(alignment: .bottom) {
            Rectangle().fill(ResonantColors.ink4).frame(height: 1)
        }
        .accessibilityIdentifier("album-compact-header")
    }

    private var titleLayout: HomeTitleLayout {
        let split = HomeTitleFitter.split(album.title)
        let isCJK = HomeTitleFitter.containsCJK(split.main)
        let title = isCJK ? split.main : split.main.lowercased()
        let width = max(100, windowSize.width - gutter * 2 - metrics.detailCoverSize
            - (metrics.compact ? 24 : 32))
        return HomeTitleFitter.fitDetail(
            title: title, edition: split.edition, maxWidth: width,
            compact: metrics.compact,
            measure: { text, size, cjk in
                HomeTitleTypography.width(text, size: size, isCJK: cjk, light: true)
            })
    }

    private var headerInfo: some View {
        let title = titleLayout
        let titleSpacing = HomeTitleTypography.actionRowSpacing(
            lastLine: title.lines.last ?? album.title,
            size: title.fontSize, lineHeight: title.lineHeight,
            isCJK: title.isCJK, light: title.usesLightWeight,
            hasEdition: title.edition != nil)
        return VStack(alignment: .leading, spacing: 0) {
            AlbumHeroTitle(title: album.title, layout: title, compact: metrics.compact)
            Spacer(minLength: titleSpacing)
            if metrics.compact && title.lines.count > 1 {
                HStack(spacing: 24) {
                    artistButton
                    Spacer(minLength: 0)
                    actionButtons(showPlaylistActions: false)
                }
                .frame(height: metrics.buttonHeight)
            } else {
                HStack(spacing: 24) {
                    artistButton
                    metadata
                }
                .frame(height: 28)
                .padding(.bottom, metrics.compact ? 10 : 16)
                actionButtons(showPlaylistActions: true)
            }
        }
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

    private var artistButton: some View {
        ResonantArtistButton(
            name: album.albumArtist,
            font: ResonantFont.display(24, weight: .regular),
            tracking: 0,
            expands: false
        ) {
            onArtist(album.albumArtist)
        }
    }

    private var metadata: some View {
        Text([
            album.year.map(String.init),
            "\(album.tracks.count) tracks",
            album.resonantRuntime,
        ].compactMap { $0 }.joined(separator: ", "))
            .font(ResonantFont.display(24, weight: .regular))
            .foregroundColor(ResonantColors.ink.opacity(0.55))
            .lineLimit(1)
            .fixedSize()
            .layoutPriority(1)
    }

    @ViewBuilder
    private func actionButtons(showPlaylistActions: Bool) -> some View {
        HStack(spacing: 10) {
            ResonantHeroButton(title: "play album", primary: true, height: metrics.buttonHeight) {
                engine.setQueue(album.tracks)
                engine.play()
            }
            ResonantHeroButton(title: "shuffle", primary: false, height: metrics.buttonHeight) {
                engine.shuffleArtist(album.tracks)
            }
            if showPlaylistActions, let playlistActions {
                AlbumActionMenu(
                    systemName: "plus",
                    label: "Add album to playlist",
                    accessibilityID: "album-add-to-playlist-button",
                    size: AlbumDetailActionLayout.buttonSize(windowWidth: windowSize.width),
                    entries: AlbumMenuEntry.playlistItems(actions: playlistActions, tracks: album.tracks)
                )
                AlbumActionMenu(
                    systemName: "ellipsis",
                    label: "More album actions",
                    accessibilityID: "album-more-button",
                    size: AlbumDetailActionLayout.buttonSize(windowWidth: windowSize.width),
                    entries: [
                        AlbumMenuEntry(title: "Play Next") { engine.playNext(album.tracks) },
                        AlbumMenuEntry(title: "Play Later") { engine.playLater(album.tracks) },
                        .divider(),
                        AlbumMenuEntry(
                            title: "Add to Playlist",
                            children: AlbumMenuEntry.playlistItems(actions: playlistActions, tracks: album.tracks)
                        ),
                    ]
                )
            }
        }
    }
}

private struct AlbumHeroTitle: View {
    let title: String
    let layout: HomeTitleLayout
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(layout.lines.enumerated()), id: \.offset) { index, line in
                Text(line)
                    .font(Font(HomeTitleTypography.font(
                        size: layout.fontSize, isCJK: layout.isCJK, light: layout.usesLightWeight)))
                    .tracking(layout.isCJK ? 0 : layout.fontSize * -0.035)
                    .foregroundColor(index == 0 ? ResonantColors.ink : ResonantColors.ink.opacity(0.55))
                    .lineLimit(1)
                    .fixedSize()
                    .offset(x: -HomeTitleTypography.leadingInk(
                        line, size: layout.fontSize, isCJK: layout.isCJK, light: layout.usesLightWeight))
                    .frame(height: layout.lineHeight, alignment: .leading)
            }
            if let edition = layout.edition, !edition.isEmpty {
                Text(layout.isCJK ? edition : edition.lowercased())
                    .font(ResonantFont.display(compact ? 20 : 24, weight: .regular))
                    .foregroundColor(ResonantColors.ink.opacity(0.72))
                    .lineLimit(1)
                    .padding(.top, compact ? 8 : 12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .help(title)
    }
}
