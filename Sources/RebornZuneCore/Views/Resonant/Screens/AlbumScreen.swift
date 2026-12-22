import AppKit
import SwiftUI

public enum AlbumArtistNavigation {
    public static func trackArtist(for track: Music) -> String? {
        track.artist ?? track.albumArtist
    }
}

public enum AlbumDetailLayout {
    public static func usesMinimumHeightLayout(windowSize: CGSize) -> Bool {
        windowSize.width < 1000 && windowSize.height <= 600
    }

    public static func coverSize(windowSize: CGSize) -> CGFloat {
        HomeHeroMetrics(windowSize: windowSize).detailCoverSize
    }

    public static func pivotTopPadding(windowSize: CGSize) -> CGFloat {
        usesMinimumHeightLayout(windowSize: windowSize)
            ? 28 : PivotNavLayout.topPadding(windowWidth: windowSize.width)
    }

    public static func pivotHeight(windowSize: CGSize) -> CGFloat {
        usesMinimumHeightLayout(windowSize: windowSize)
            ? 72 : PivotNavLayout.height(windowWidth: windowSize.width)
    }

    public static func backTopPadding(windowSize: CGSize) -> CGFloat {
        if usesMinimumHeightLayout(windowSize: windowSize) { return 4 }
        return windowSize.width < 1000 ? 12 : 16
    }

    public static func backHeight(windowSize: CGSize) -> CGFloat {
        if usesMinimumHeightLayout(windowSize: windowSize) { return 32 }
        return windowSize.width < 1000 ? 40 : 44
    }

    public static func spaceBeforeHeader(windowSize: CGSize) -> CGFloat {
        if usesMinimumHeightLayout(windowSize: windowSize) { return 0 }
        return HomeHeroMetrics(windowSize: windowSize).compact ? 12 : 20
    }

    public static func spaceAfterHeader(windowSize: CGSize) -> CGFloat {
        if usesMinimumHeightLayout(windowSize: windowSize) { return 0 }
        return HomeHeroMetrics(windowSize: windowSize).compact ? 8 : 28
    }

    public static func combinesArtistAndActions(windowSize: CGSize, titleLineCount: Int) -> Bool {
        HomeHeroMetrics(windowSize: windowSize).compact && titleLineCount > 1
    }

    public static func metadataBottomPadding(windowSize: CGSize) -> CGFloat {
        if usesMinimumHeightLayout(windowSize: windowSize) { return 0 }
        return HomeHeroMetrics(windowSize: windowSize).compact ? 10 : 16
    }

    public static func showsStandaloneDiscHeading(windowSize: CGSize) -> Bool {
        !usesMinimumHeightLayout(windowSize: windowSize)
    }

    public static func inlineDiscNumber(
        for row: AlbumTrackPresentation,
        windowSize: CGSize
    ) -> Int? {
        guard usesMinimumHeightLayout(windowSize: windowSize), row.discHeading != nil else { return nil }
        return row.track.discNumber ?? 1
    }

    public static func titleWidth(windowSize: CGSize) -> CGFloat {
        let metrics = HomeHeroMetrics(windowSize: windowSize)
        return max(100, windowSize.width - metrics.gutter * 2
            - coverSize(windowSize: windowSize) - (metrics.compact ? 24 : 32))
    }
}

public enum AlbumDetailActionLayout {
    public static let iconSize: CGFloat = 18

    public static func buttonSize(windowWidth: CGFloat) -> CGFloat {
        windowWidth < 1280 ? 36 : 44
    }

    public static func secondaryFontSize(windowWidth: CGFloat) -> CGFloat {
        windowWidth < 1280 ? 19 : 21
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
    let trackAvailability: ((Music) async -> TrackAvailability)?

    @State private var headerBottom = CGFloat.greatestFiniteMagnitude
    @State private var headerHeight: CGFloat = 0
    @State private var trackInteraction = ResonantTrackInteractionState()
    @State private var availabilityByTrackID: [String: TrackAvailability] = [:]
    @State private var scrollPosition: ScrollPosition
    @State private var scrollOffset: CGFloat
    @State private var focusedOptionsTrackID: String?
    @State private var focusRequest: UInt = 0
    @State private var focusedTrackID: String?
    @FocusState private var artistCreditFocused: Bool
    @Environment(\.resonantWindowSize) private var windowSize

    public init(album: Album, spacing: ResonantSpacing,
                engine: PlaybackEngine,
                router: ResonantRouter,
                onBack: @escaping () -> Void,
                onArtist: @escaping (String) -> Void,
                playlistActions: PlaylistActions? = nil,
                trackAvailability: ((Music) async -> TrackAvailability)? = nil) {
        self.album = album
        self.spacing = spacing
        self.engine = engine
        self.router = router
        self.onBack = onBack
        self.onArtist = onArtist
        self.playlistActions = playlistActions
        self.trackAvailability = trackAvailability
        let restored = router.albumDetailState(for: album.id)
        _scrollPosition = State(initialValue: ScrollPosition(
            point: CGPoint(x: 0, y: restored.scrollOffset)))
        _scrollOffset = State(initialValue: restored.scrollOffset)
    }

    private var metrics: HomeHeroMetrics { HomeHeroMetrics(windowSize: windowSize) }
    private var gutter: CGFloat { metrics.gutter }
    private var actionHeight: CGFloat {
        AlbumDetailActionLayout.buttonSize(windowWidth: windowSize.width)
    }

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
                PivotNav(
                    router: router, spacing: spacing,
                    topPadding: AlbumDetailLayout.pivotTopPadding(windowSize: windowSize),
                    height: AlbumDetailLayout.pivotHeight(windowSize: windowSize))
                ResonantBackRow(
                    destination: router.backLabel?.lowercased() ?? "albums", action: onBack,
                    topPadding: AlbumDetailLayout.backTopPadding(windowSize: windowSize),
                    height: AlbumDetailLayout.backHeight(windowSize: windowSize))
                if ResonantDetailLayout.isHeaderCollapsed(headerBottom: headerBottom) {
                    compactHeader
                }
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            heroHeader
                                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) {
                                    headerHeight = $0
                                    headerBottom = headerHeight - scrollOffset
                                }
                            ForEach(album.trackPresentation) { (row: AlbumTrackPresentation) in
                                if let heading = row.discHeading,
                                   AlbumDetailLayout.showsStandaloneDiscHeading(windowSize: windowSize) {
                                    ResonantText(heading, style: .labelS, color: ResonantColors.ink.opacity(0.72))
                                        .padding(.top, 24)
                                        .padding(.bottom, 8)
                                }
                                albumRow(row, proxy: proxy)
                            }
                        }
                        .frame(width: max(0, windowSize.width - gutter * 2), alignment: .leading)
                        .padding(.horizontal, gutter)
                        .padding(.bottom, 24)
                    }
                    .scrollPosition($scrollPosition)
                    .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y }) { _, offset in
                        scrollOffset = offset
                        router.updateAlbumDetailState(for: album.id) { $0.scrollOffset = offset }
                        guard headerHeight > 0 else { return }
                        headerBottom = headerHeight - offset
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onDisappear { persistState() }
        .onChange(of: focusedTrackID) { _, value in
            if let value, focusedOptionsTrackID != value {
                focusedOptionsTrackID = nil
                persistFocus(.track(value))
            }
        }
        .task(id: album.id) {
            let restored = router.albumDetailState(for: album.id)
            headerBottom = .greatestFiniteMagnitude
            trackInteraction = restored.trackInteraction
            scrollOffset = restored.scrollOffset
            scrollPosition = ScrollPosition(point: CGPoint(x: 0, y: restored.scrollOffset))
            await Task.yield()
            restoreFocus(restored.focusedTarget)
        }
        .task(id: album.tracks.map(\.id)) {
            guard let trackAvailability else {
                availabilityByTrackID = [:]
                return
            }
            availabilityByTrackID = [:]
            for track in album.tracks {
                if Task.isCancelled { return }
                availabilityByTrackID[track.id] = await trackAvailability(track)
            }
        }
    }

    private func albumRow(
        _ row: AlbumTrackPresentation,
        proxy: ScrollViewProxy
    ) -> some View {
        ResonantTrackRow(
            variant: .album,
            palette: .onArt,
            number: row.displayNumber,
            inlineDiscNumber: AlbumDetailLayout.inlineDiscNumber(for: row, windowSize: windowSize),
            track: row.track,
            playing: engine.currentItem?.id == row.track.id,
            selected: trackInteraction.selectedTrackIDs.contains(row.track.id),
            disabled: availabilityByTrackID[row.track.id] == .missing,
            playlistActions: playlistActions,
            onPlay: { play(row.track, at: row.queueIndex) },
            onSelect: { select(row.track.id) },
            onPlayNext: { engine.playNext(row.track) },
            onPlayLater: { engine.playLater(row.track) },
            onOpenArtist: AlbumArtistNavigation.trackArtist(for: row.track).map { artist in
                { onArtist(artist) }
            },
            optionsFocusRequest: focusedOptionsTrackID == row.track.id ? focusRequest : 0,
            onOptionsFocusChange: { focused in
                if focused {
                    artistCreditFocused = false
                    if focusedTrackID != row.track.id { focusedTrackID = nil }
                    focusedOptionsTrackID = row.track.id
                    persistFocus(.options(row.track.id))
                } else if focusedTrackID == row.track.id {
                    focusedOptionsTrackID = nil
                    persistFocus(.track(row.track.id))
                }
            },
            rowFocusRequest: focusedTrackID == row.track.id
                && focusedOptionsTrackID != row.track.id ? focusRequest : 0,
            onRowFocusChange: { focused in
                if focused {
                    artistCreditFocused = false
                    if focusedOptionsTrackID != row.track.id { focusedOptionsTrackID = nil }
                    focusedTrackID = row.track.id
                    persistFocus(.track(row.track.id))
                } else if focusedTrackID == row.track.id
                            && focusedOptionsTrackID != row.track.id {
                    focusedTrackID = nil
                }
            }
        )
        .accessibilityIdentifier("album-track-\(row.track.id)")
        .id(row.track.id)
        .onKeyPress(keys: [.upArrow, .downArrow]) { press in
            moveTrackFocus(from: row.track.id, press: press, proxy: proxy)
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
        artistCreditFocused = false
        focusedOptionsTrackID = nil
        focusedTrackID = id
        focusRequest &+= 1
        trackInteraction.handle(.singleClick, trackID: id)
        persistSelection()
        persistFocus(.track(id))
        proxy.scrollTo(id, anchor: .center)
        return .handled
    }

    private var currentFocus: DetailFocusTarget? {
        if artistCreditFocused { return .artistCredit }
        if let focusedOptionsTrackID { return .options(focusedOptionsTrackID) }
        if let focusedTrackID { return .track(focusedTrackID) }
        return nil
    }

    private func persistFocus(_ target: DetailFocusTarget) {
        router.updateAlbumDetailState(for: album.id) { $0.focusedTarget = target }
    }

    private func persistState() {
        router.updateAlbumDetailState(for: album.id) {
            $0.scrollOffset = scrollOffset
            if let currentFocus { $0.focusedTarget = currentFocus }
        }
    }

    private func persistSelection() {
        router.updateAlbumDetailState(for: album.id) { $0.trackInteraction = trackInteraction }
    }

    private func restoreFocus(_ target: DetailFocusTarget?) {
        switch target {
        case .track(let id):
            focusedTrackID = id
            focusRequest &+= 1
        case .options(let id):
            focusedOptionsTrackID = id
            focusRequest &+= 1
        case .artistCredit:
            focusedOptionsTrackID = nil
            focusedTrackID = nil
            artistCreditFocused = true
        default:
            break
        }
    }

    private func play(_ track: Music, at index: Int) {
        trackInteraction.handle(
            .returnKey, trackID: track.id, orderedTrackIDs: album.tracks.map(\.id))
        persistSelection()
        engine.setQueue(album.tracks, startingAt: index)
        engine.play()
    }

    private func select(_ trackID: String) {
        let event = ResonantTrackInteractionState.clickEvent(
            modifiers: NSApp.currentEvent?.modifierFlags.union(NSEvent.modifierFlags) ?? NSEvent.modifierFlags)
        trackInteraction.handle(event, trackID: trackID, orderedTrackIDs: album.tracks.map(\.id))
        artistCreditFocused = false
        focusedOptionsTrackID = nil
        focusedTrackID = trackID
        focusRequest &+= 1
        persistSelection()
        router.updateAlbumDetailState(for: album.id) { $0.takeSelectionFocus(trackID) }
    }

    private var heroHeader: some View {
        HStack(alignment: ResonantDetailLayout.alignsHeroActionsWithCoverBottom(
            compact: metrics.compact, titleLineCount: titleLayout.lines.count) ? .bottom : .top,
               spacing: metrics.compact ? 24 : 32) {
            CoverArt(entry: album.coverEntry)
                .frame(width: AlbumDetailLayout.coverSize(windowSize: windowSize),
                       height: AlbumDetailLayout.coverSize(windowSize: windowSize))
            headerInfo
                .frame(minWidth: 0, maxWidth: .infinity,
                       minHeight: AlbumDetailLayout.coverSize(windowSize: windowSize),
                       alignment: .topLeading)
        }
        .padding(.top, AlbumDetailLayout.spaceBeforeHeader(windowSize: windowSize))
        .padding(.bottom, AlbumDetailLayout.spaceAfterHeader(windowSize: windowSize))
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
        return HomeTitleFitter.fitDetail(
            title: title, edition: split.edition,
            maxWidth: AlbumDetailLayout.titleWidth(windowSize: windowSize),
            compact: metrics.compact,
            heightSafeTwoLines: AlbumDetailLayout.usesMinimumHeightLayout(windowSize: windowSize),
            measure: { text, size, cjk in
                HomeTitleTypography.width(text, size: size, isCJK: cjk, light: true)
            })
    }

    @ViewBuilder
    private var headerInfo: some View {
        let title = titleLayout
        let titleSpacing = HomeTitleTypography.actionRowSpacing(
            lastLine: title.lines.last ?? album.title,
            size: title.fontSize, lineHeight: title.lineHeight,
            isCJK: title.isCJK, light: title.usesLightWeight,
            hasEdition: title.edition != nil)
        let showsTitleEdition = !(AlbumDetailLayout.usesMinimumHeightLayout(windowSize: windowSize)
            && title.lines.count > 1)
        VStack(alignment: .leading, spacing: 0) {
            AlbumHeroTitle(
                title: album.title, layout: title, compact: metrics.compact,
                showsEdition: showsTitleEdition)
            Spacer(minLength: titleSpacing)
            if AlbumDetailLayout.combinesArtistAndActions(
                windowSize: windowSize, titleLineCount: title.lines.count) {
                HStack(spacing: AlbumDetailLayout.usesMinimumHeightLayout(windowSize: windowSize) ? 16 : 24) {
                    artistButton
                    if !showsTitleEdition, let edition = title.edition {
                        compactEdition(edition)
                    }
                    Spacer(minLength: 0)
                    actionButtons()
                }
                .frame(height: actionHeight)
            } else {
                HStack(spacing: 24) {
                    artistButton
                    metadata
                }
                .frame(height: 28)
                .padding(.bottom, AlbumDetailLayout.metadataBottomPadding(windowSize: windowSize))
                actionButtons()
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

    private func compactEdition(_ edition: String) -> some View {
        Text(titleLayout.isCJK ? edition : edition.lowercased())
            .font(ResonantFont.display(20, weight: .regular))
            .foregroundColor(ResonantColors.ink.opacity(0.72))
            .lineLimit(1)
            .frame(maxWidth: 160, alignment: .leading)
            .help(edition)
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
        .focused($artistCreditFocused)
        .onChange(of: artistCreditFocused) { _, focused in
            guard focused else { return }
            focusedOptionsTrackID = nil
            focusedTrackID = nil
            persistFocus(.artistCredit)
        }
        .accessibilityIdentifier("album-artist-button")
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
    private var playAlbumAction: some View {
        ResonantHeroButton(title: "play album", primary: true, height: actionHeight) {
            engine.setQueue(album.tracks)
            engine.play()
        }
        .accessibilityIdentifier("album-play-button")
    }

    @ViewBuilder
    private var shuffleAction: some View {
        CollectionActionWord("shuffle", height: actionHeight, accessibilityID: "album-shuffle-button") {
            engine.shuffleArtist(album.tracks)
        }
    }

    @ViewBuilder
    private var addQueueAction: some View {
        CollectionActionWord(
            "add to queue", height: actionHeight,
            accessibilityID: "album-add-queue-button"
        ) {
            engine.playLater(album.tracks)
        }
    }

    @ViewBuilder
    private var addPlaylistAction: some View {
        if let playlistActions {
            AlbumTextMenu(
                title: "add to playlist",
                accessibilityLabel: "Add album to playlist",
                accessibilityID: "album-add-to-playlist-button",
                fontSize: AlbumDetailActionLayout.secondaryFontSize(windowWidth: windowSize.width),
                width: actionHeight == 44 ? 110 : 100,
                height: actionHeight,
                entries: AlbumMenuEntry.playlistItems(
                    actions: playlistActions, tracks: album.tracks),
                rowFocused: false
            )
        }
    }

    @ViewBuilder
    private func actionButtons() -> some View {
        HStack(spacing: 18) {
            playAlbumAction
            shuffleAction
            addQueueAction
            addPlaylistAction
        }
        .layoutPriority(1)
    }

}

private struct AlbumHeroTitle: View {
    let title: String
    let layout: HomeTitleLayout
    let compact: Bool
    var showsEdition: Bool = true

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
            if let edition = layout.edition, !edition.isEmpty, showsEdition {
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
