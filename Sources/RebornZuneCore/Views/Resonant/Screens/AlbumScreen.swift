import AppKit
import SwiftUI

public enum AlbumArtistNavigation {
    public static func trackArtist(for track: Music) -> String? {
        track.artist ?? track.albumArtist
    }
}

enum AlbumDetailActionLayout {
    static let iconSize: CGFloat = 18
    static let actionSpacing: CGFloat = 18

    static func buttonSize(windowSize: CGSize) -> CGFloat {
        windowSize.width >= 1280 && windowSize.height >= 800 ? 44 : 36
    }

    static func secondaryFontSize(windowWidth: CGFloat) -> CGFloat {
        windowWidth < 1280 ? 19 : 21
    }

    static func playlistButtonWidth(windowSize: CGSize) -> CGFloat {
        windowSize.width >= 1280 && windowSize.height >= 800 ? 110 : 100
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
    @State private var artistCreditFocusRequest: UInt = 0
    @State private var pendingRestoreScroll: CGFloat? = nil
    @State private var focusedTrackID: String?
    @FocusState private var artistCreditFocused: Bool
    @Environment(\.resonantWindowSize) private var windowSize
    @Environment(\.displayScale) private var displayScale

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
                ResonantBackRow(
                    destination: router.backLabel?.lowercased() ?? "albums", action: onBack)
                ZStack(alignment: .top) {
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
                    if ResonantDetailLayout.isHeaderCollapsed(headerBottom: headerBottom) {
                        compactHeader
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
            pendingRestoreScroll = restored.focusedTarget != nil ? restored.scrollOffset : nil
            applyRestoredScroll(restored.scrollOffset)
            await Task.yield()
            restoreFocus(restored.focusedTarget)
            guard let target = pendingRestoreScroll else { return }
            for delayMs in [60, 180, 400] {
                try? await Task.sleep(for: .milliseconds(delayMs))
                guard !Task.isCancelled else { return }
                if abs(scrollOffset - target) > 0.5 {
                    applyRestoredScroll(target)
                }
            }
            pendingRestoreScroll = nil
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
            playbackDisabled: trackAvailability != nil && availabilityByTrackID[row.track.id] == nil,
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
                    focusedTrackID = nil
                    focusedOptionsTrackID = row.track.id
                    persistFocus(.options(row.track.id))
                    applyPendingRestoredScroll()
                } else if focusedOptionsTrackID == row.track.id {
                    focusedOptionsTrackID = nil
                }
            },
            rowFocusRequest: focusedTrackID == row.track.id
                && focusedOptionsTrackID != row.track.id ? focusRequest : 0,
            onRowFocusChange: { focused in
                if focused {
                    artistCreditFocused = false
                    focusedOptionsTrackID = nil
                    focusedTrackID = row.track.id
                    persistFocus(.track(row.track.id))
                    applyPendingRestoredScroll()
                } else if focusedTrackID == row.track.id {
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

    private func applyPendingRestoredScroll() {
        guard let target = pendingRestoreScroll else { return }
        DispatchQueue.main.async {
            self.applyRestoredScroll(target)
        }
        DispatchQueue.main.async {
            DispatchQueue.main.async {
                self.applyRestoredScroll(target)
            }
        }
    }

    private func applyRestoredScroll(_ target: CGFloat) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            scrollPosition = ScrollPosition(point: CGPoint(x: 0, y: target))
            scrollOffset = target
        }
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
            artistCreditFocusRequest &+= 1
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

    private var headerPlan: AlbumHeaderPlan {
        AlbumDetailLayout.headerPlan(
            title: album.title,
            artist: album.albumArtist,
            hasPlaylistActions: playlistActions != nil,
            windowSize: windowSize,
            pixelScale: displayScale,
            measureTitle: { text, size, isCJK in
                HomeTitleTypography.width(
                    text, size: size, isCJK: isCJK,
                    light: AlbumDetailLayout.usesLightTitleWeight(
                        size: size, isCJK: isCJK,
                        compact: AlbumDetailLayout.isCompact(windowSize: windowSize)))
            },
            measureUI: { text, size in
                NSAttributedString(string: text, attributes: [
                    .font: ResonantTextStyle.title1.appKitFont(size: size, text: text)
                ]).size().width
            })
    }

    private var heroHeader: some View {
        let plan = headerPlan
        return Group {
            if plan.isCompact {
                HStack(alignment: .bottom, spacing: plan.columnGap) {
                    CoverArt(entry: album.coverEntry)
                        .frame(width: plan.coverSize, height: plan.coverSize)
                        .accessibilityIdentifier("album-cover")
                    compactHeaderInfo(plan)
                        .frame(width: plan.titleWidth, height: plan.headerHeight, alignment: .top)
                }
                .frame(
                    width: max(0, windowSize.width - gutter * 2),
                    height: plan.headerHeight,
                    alignment: .bottom)
            } else {
                HStack(alignment: .top, spacing: plan.columnGap) {
                    CoverArt(entry: album.coverEntry)
                        .frame(width: plan.coverSize, height: plan.coverSize)
                        .accessibilityIdentifier("album-cover")
                    nonCompactHeaderInfo(plan)
                        .frame(minWidth: 0, maxWidth: .infinity, minHeight: plan.coverSize, alignment: .topLeading)
                }
                .padding(.top, AlbumDetailLayout.spaceBeforeHeader(windowSize: windowSize))
                .padding(.bottom, AlbumDetailLayout.spaceAfterHeader(windowSize: windowSize))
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

    private var compactHeader: some View {
        AlbumCompactHeader(
            album: album, gutter: gutter, onArtist: onArtist,
            onPlay: { engine.setQueue(album.tracks); engine.play() })
    }

    private func compactHeaderInfo(_ plan: AlbumHeaderPlan) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            AlbumHeroTitle(
                title: album.title, layout: plan.titleLayout, compact: true,
                showsEdition: plan.editionPlacement == .standalone,
                editionFullText: plan.standaloneEditionFullText)
            Spacer(minLength: AlbumDetailLayout.titleActionGap)
            if plan.combinesArtistAndActions {
                HStack(spacing: 16) {
                    artistButton
                    if let inline = plan.inlineEdition {
                        inlineEdition(inline, fullText: plan.inlineEditionFullText ?? inline)
                    }
                    Spacer(minLength: 16)
                    actionButtons(plan)
                }
                .frame(height: plan.actionHeight)
            } else {
                HStack(spacing: 24) {
                    artistButton
                    metadata
                }
                .frame(height: 28)
                .padding(.bottom, plan.metadataBottomPadding)
                actionButtons(plan)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func nonCompactHeaderInfo(_ plan: AlbumHeaderPlan) -> some View {
        let title = plan.titleLayout
        let titleSpacing = HomeTitleTypography.actionRowSpacing(
            lastLine: title.lines.last ?? album.title,
            size: title.fontSize, lineHeight: title.lineHeight,
            isCJK: title.isCJK, light: title.usesLightWeight,
            hasEdition: title.edition != nil)
        return VStack(alignment: .leading, spacing: 0) {
            AlbumHeroTitle(
                title: album.title, layout: title, compact: false,
                showsEdition: plan.editionPlacement == .standalone,
                editionFullText: plan.standaloneEditionFullText)
            Spacer(minLength: titleSpacing)
            HStack(spacing: 24) {
                artistButton
                metadata
            }
            .frame(height: 28)
            .padding(.bottom, plan.metadataBottomPadding)
            actionButtons(plan)
        }
    }

    private func inlineEdition(_ display: String, fullText: String) -> some View {
        Text(display)
            .font(ResonantFont.display(headerPlan.editionFontSize, weight: .regular))
            .foregroundColor(ResonantColors.ink.opacity(0.72))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: true)
            .help(fullText)
            .accessibilityLabel(fullText)
            .accessibilityIdentifier("album-inline-edition")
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
        .background(AlbumFocusRestoreAnchorView(request: artistCreditFocusRequest) {
            artistCreditFocused = true
        })
        .onChange(of: artistCreditFocused) { _, focused in
            guard focused else { return }
            focusedOptionsTrackID = nil
            focusedTrackID = nil
            persistFocus(.artistCredit)
            applyPendingRestoredScroll()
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
            .fixedSize(horizontal: true, vertical: false)
        .layoutPriority(1)
    }

    @ViewBuilder
    private func playAlbumAction(_ plan: AlbumHeaderPlan) -> some View {
        ResonantHeroButton(title: "play album", primary: true, height: plan.actionHeight) {
            engine.setQueue(album.tracks)
            engine.play()
        }
        .accessibilityIdentifier("album-play-button")
    }

    @ViewBuilder
    private func shuffleAction(_ plan: AlbumHeaderPlan) -> some View {
        CollectionActionWord("shuffle", height: plan.actionHeight, fontSize: plan.secondaryFontSize, accessibilityID: "album-shuffle-button") {
            engine.shuffleArtist(album.tracks)
        }
    }

    @ViewBuilder
    private func addQueueAction(_ plan: AlbumHeaderPlan) -> some View {
        CollectionActionWord(
            "add to queue", height: plan.actionHeight, fontSize: plan.secondaryFontSize,
            accessibilityID: "album-add-queue-button"
        ) {
            engine.playLater(album.tracks)
        }
    }

    @ViewBuilder
    private func addPlaylistAction(_ plan: AlbumHeaderPlan) -> some View {
        if let playlistActions {
            AlbumTextMenu(
                title: "add to playlist",
                accessibilityLabel: "Add album to playlist",
                accessibilityID: "album-add-to-playlist-button",
                fontSize: plan.secondaryFontSize,
                width: plan.playlistButtonWidth,
                height: plan.actionHeight,
                entries: AlbumMenuEntry.playlistItems(
                    actions: playlistActions, tracks: album.tracks),
                rowFocused: false
            )
        }
    }

    @ViewBuilder
    private func actionButtons(_ plan: AlbumHeaderPlan) -> some View {
        HStack(spacing: AlbumDetailActionLayout.actionSpacing) {
            playAlbumAction(plan)
            shuffleAction(plan)
            addQueueAction(plan)
            addPlaylistAction(plan)
        }
        .fixedSize(horizontal: true, vertical: false)
        .layoutPriority(1)
    }

}

private struct AlbumHeroTitle: View {
    let title: String
    let layout: HomeTitleLayout
    let compact: Bool
    var showsEdition: Bool = true
    var editionFullText: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(layout.lines.enumerated()), id: \.offset) { index, line in
                    Text(line)
                        .font(Font(HomeTitleTypography.font(
                            size: layout.fontSize, isCJK: layout.isCJK, light: layout.usesLightWeight)))
                        .tracking(layout.isCJK ? 0 : layout.fontSize * -0.035)
                        .foregroundColor(index == 0 ? ResonantColors.ink : ResonantColors.ink.opacity(0.55))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: true)
                        .offset(x: -HomeTitleTypography.leadingInk(
                            line, size: layout.fontSize, isCJK: layout.isCJK, light: layout.usesLightWeight))
                        .frame(height: layout.lineHeight, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityIdentifier("album-title")
            .help(title)
            if let edition = layout.edition, !edition.isEmpty, showsEdition {
                Text(layout.isCJK ? edition : edition.lowercased())
                    .font(ResonantFont.display(compact ? 20 : 24, weight: .regular))
                    .foregroundColor(ResonantColors.ink.opacity(0.72))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: true)
                    .frame(height: compact ? 24 : 32, alignment: .leading)
                    .padding(.top, compact ? 8 : 12)
                    .help(editionFullText ?? edition)
                    .accessibilityLabel(editionFullText ?? edition)
                    .accessibilityIdentifier("album-standalone-edition")
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

struct AlbumCompactHeader: View {
    let album: Album
    let gutter: CGFloat
    let onArtist: (String) -> Void
    let onPlay: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            CoverArt(entry: album.coverEntry)
                .frame(width: 36, height: 36)
            ResonantText(album.title, style: .title1)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .help(album.title)
            ResonantArtistButton(
                name: album.albumArtist,
                font: ResonantFont.display(19, weight: .regular),
                tracking: 0,
                expands: false
            ) {
                onArtist(album.albumArtist)
            }
            .frame(maxWidth: 220, alignment: .leading)
            .layoutPriority(1)
            .accessibilityIdentifier("album-compact-artist-button")
            ResonantButton("Play", variant: .primary, size: .s, action: onPlay)
                .layoutPriority(1)
        }
        .padding(.horizontal, gutter)
        .frame(height: ResonantDetailLayout.compactHeaderHeight)
        .background(ResonantColors.paper.opacity(0.9))
        .overlay(alignment: .bottom) {
            Rectangle().fill(ResonantColors.ink4).frame(height: 1)
        }
    }
}
