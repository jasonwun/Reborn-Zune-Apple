import AppKit
import SwiftUI

public enum AlbumArtistNavigation {
    public static func trackArtist(for track: Music) -> String? {
        track.artist ?? track.albumArtist
    }
}

enum AlbumDetailActionLayout {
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

    @State private var headerHeight: CGFloat = 0
    @State private var trackInteraction: ResonantTrackInteractionState
    @State private var availabilityModel: AlbumTrackAvailabilityModel
    @State private var availabilityLoader: TrackAvailabilityLoader
    @State private var restorationController: AlbumRestorationController
    @State private var focusSyncBox: AlbumFocusSyncBox
    @State private var scrollOffset: CGFloat
    @State private var focusedOptionsTrackID: String?
    @State private var focusRequest: UInt = 0
    @State private var focusedTrackID: String?
    @State private var revealedOptionsTrackID: String?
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
        _scrollOffset = State(initialValue: restored.scrollOffset)
        _trackInteraction = State(initialValue: restored.trackInteraction)
        _availabilityModel = State(initialValue: AlbumTrackAvailabilityModel(hasProvider: trackAvailability != nil))
        _availabilityLoader = State(initialValue: TrackAvailabilityLoader())
        _restorationController = State(initialValue: AlbumRestorationController(restored: restored))
        _focusSyncBox = State(initialValue: AlbumFocusSyncBox())
        if case .options(let oid) = restored.focusedTarget {
            _revealedOptionsTrackID = State(initialValue: oid)
        }
    }

    private var metrics: HomeHeroMetrics { HomeHeroMetrics(windowSize: windowSize) }
    private var gutter: CGFloat { metrics.gutter }
    private var headerBottom: CGFloat {
        headerHeight > 0 ? headerHeight - scrollOffset : .greatestFiniteMagnitude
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
                    }
                    if ResonantDetailLayout.isHeaderCollapsed(headerBottom: headerBottom) {
                        compactHeader
                    }
                }
                .background(AlbumRestorationBridgeView(
                    controller: restorationController,
                    onScrollOffsetChange: { y in handleBridgeScrollOffset(y) },
                    onRestorationFinished: { clipY, focus in handleRestorationFinished(clipY, focus) },
                    onRestorationEndedWithoutCommit: { clipY in handleRestorationEndedWithoutCommit(clipY) },
                    onUserFocusEvent: { syncPersistedFocusFromResponder() },
                    isRouteActive: { isCurrentAlbumRoute }))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onChange(of: engine.currentItem?.id) { _, newID in
            availabilityModel.noteExternalCurrentItem(newID)
        }
        .onChange(of: engine.state) { _, newState in
            availabilityModel.noteEngineStateChanged(newState)
        }
        .onChange(of: router.route) { _, _ in
            if !isCurrentAlbumRoute { availabilityModel.cancelPendingPlay() }
        }
        .onDisappear {
            availabilityModel.cancelPendingPlay()
            availabilityLoader.cancel()
            focusSyncBox.cancel()
            restorationController.hostWindow = nil
            restorationController.abortForTeardown()
        }
        .task(id: album.tracks.map(\.id)) {
            guard let trackAvailability else {
                availabilityLoader.cancel()
                availabilityModel.hasProvider = false
                availabilityModel.resetAvailability()
                return
            }
            availabilityModel.hasProvider = true
            availabilityModel.resetAvailability()
            availabilityModel.noteModelStartedCurrentItem(engine.currentItem?.id)
            availabilityLoader.start(tracks: album.tracks, provider: trackAvailability) { track, value in
                if let start = availabilityModel.applyResolved(
                    trackID: track.id, value: value, tracks: album.tracks,
                    engine: engine, isRouteActive: isCurrentAlbumRoute) {
                    executePlayback(start, requestedTrackID: track.id)
                }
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
            disabled: availabilityModel.isMissing(row.track.id),
            playbackDisabled: trackAvailability != nil && availabilityModel.availabilityByTrackID[row.track.id] == nil,
            allowsPendingPlayIntent: trackAvailability != nil,
            playlistActions: playlistActions,
            onPlay: { play(row.track, at: row.queueIndex) },
            onSelect: { select(row.track.id) },
            onSelectModifiers: { mods in select(row.track.id, modifiers: mods) },
            onPlayNext: { if availabilityModel.canImmediatelyQueueTrack(row.track.id) { engine.playNext(row.track) } },
            onPlayLater: { if availabilityModel.canImmediatelyQueueTrack(row.track.id) { engine.playLater(row.track) } },
            onOpenArtist: AlbumArtistNavigation.trackArtist(for: row.track).map { artist in
                { onArtist(artist) }
            },
            optionsFocusRequest: 0,
            onOptionsFocusChange: { focused in
                if focused {
                    focusedOptionsTrackID = row.track.id
                    focusedTrackID = nil
                    persistFocus(.options(row.track.id))
                } else {
                    if focusedOptionsTrackID == row.track.id { focusedOptionsTrackID = nil }
                    scheduleFocusSyncFromResponder()
                }
            },
            rowFocusRequest: focusedTrackID == row.track.id
                && focusedOptionsTrackID != row.track.id ? focusRequest : 0,
            onRowFocusChange: { focused in
                if focused {
                    focusedOptionsTrackID = nil
                    focusedTrackID = row.track.id
                    persistFocus(.track(row.track.id))
                } else {
                    if focusedTrackID == row.track.id { focusedTrackID = nil }
                    scheduleFocusSyncFromResponder()
                }
            },
            revealsActions: revealedOptionsTrackID == row.track.id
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
        focusedOptionsTrackID = nil
        focusedTrackID = id
        focusRequest &+= 1
        trackInteraction.handle(.singleClick, trackID: id)
        persistSelection()
        persistFocus(.track(id))
        proxy.scrollTo(id, anchor: .center)
        return .handled
    }

    private var isCurrentAlbumRoute: Bool {
        if case .album(let id) = router.route { return id == album.id }
        return false
    }

    private func handleBridgeScrollOffset(_ y: CGFloat) {
        guard isCurrentAlbumRoute else { return }
        if abs(scrollOffset - y) > 0.5 { scrollOffset = y }
        if !restorationController.isRestoring,
           abs(router.albumDetailState(for: album.id).scrollOffset - y) > 0.5 {
            router.updateAlbumDetailState(for: album.id) { $0.scrollOffset = y }
        }
    }

    private func handleRestorationEndedWithoutCommit(_ clipY: CGFloat) {
        guard isCurrentAlbumRoute else { return }
        // Update only local geometry for header collapse; keep saved router snapshot intact.
        scrollOffset = clipY
        revealedOptionsTrackID = nil
    }

    private func handleRestorationFinished(_ clipY: CGFloat, _ focus: DetailFocusTarget?) {
        guard isCurrentAlbumRoute else { return }
        scrollOffset = clipY
        revealedOptionsTrackID = nil
        let current = router.albumDetailState(for: album.id)
        guard abs(current.scrollOffset - clipY) > 0.001 || current.focusedTarget != focus else { return }
        router.updateAlbumDetailState(for: album.id) { st in
            st.scrollOffset = clipY
            st.focusedTarget = focus
        }
    }

    private func syncPersistedFocusFromResponder() {
        guard isCurrentAlbumRoute, let window = restorationController.hostWindow else { return }
        let target = AlbumFocusTargetLookup.targetFromFirstResponder(in: window)
        guard router.albumDetailState(for: album.id).focusedTarget != target else { return }
        router.updateAlbumDetailState(for: album.id) { $0.focusedTarget = target }
    }

    private func scheduleFocusSyncFromResponder() {
        focusSyncBox.schedule { syncPersistedFocusFromResponder() }
    }

    private func persistFocus(_ target: DetailFocusTarget) {
        guard isCurrentAlbumRoute,
              router.albumDetailState(for: album.id).focusedTarget != target else { return }
        router.updateAlbumDetailState(for: album.id) { $0.focusedTarget = target }
    }

    private func persistSelection() {
        guard isCurrentAlbumRoute else { return }
        router.updateAlbumDetailState(for: album.id) { $0.trackInteraction = trackInteraction }
    }

    private func play(_ track: Music, at _: Int) {
        switch availabilityModel.playDecision(for: track.id, tracks: album.tracks) {
        case .start(let start):
            executePlayback(start, requestedTrackID: track.id)
        case .deferUntilAvailable:
            availabilityModel.noteDeferredPlayBaseline(currentItemID: engine.currentItem?.id, state: engine.state)
            trackInteraction.handle(
                .returnKey, trackID: track.id, orderedTrackIDs: album.tracks.map(\.id))
            persistSelection()
        case .doNotPlay:
            break
        }
    }

    private func executePlayback(_ start: AlbumPlaybackStart, requestedTrackID: String) {
        guard isCurrentAlbumRoute, !start.queue.isEmpty else { return }
        trackInteraction.handle(
            .returnKey, trackID: requestedTrackID, orderedTrackIDs: album.tracks.map(\.id))
        persistSelection()
        engine.setQueue(start.queue, startingAt: start.startIndex)
        engine.play()
        availabilityModel.noteModelStartedCurrentItem(engine.currentItem?.id)
        availabilityModel.noteImmediateStartExecuted(engine: engine, tracks: album.tracks)
    }

    private func playWholeAlbum() {
        availabilityModel.playWholeAlbum(engine: engine, tracks: album.tracks)
    }

    private func shuffleWholeAlbum() {
        availabilityModel.shuffleWholeAlbum(engine: engine, tracks: album.tracks)
    }

    private func addWholeAlbumToQueue() {
        availabilityModel.addWholeAlbumToQueue(engine: engine, tracks: album.tracks)
    }

    private func playNextWholeAlbum() {
        availabilityModel.playNextWholeAlbum(engine: engine, tracks: album.tracks)
    }

    private func select(_ trackID: String, modifiers pointerModifiers: NSEvent.ModifierFlags? = nil) {
        let flags = pointerModifiers
            ?? (NSApp.currentEvent?.modifierFlags.union(NSEvent.modifierFlags) ?? NSEvent.modifierFlags)
        let event = ResonantTrackInteractionState.clickEvent(modifiers: flags)
        trackInteraction.handle(event, trackID: trackID, orderedTrackIDs: album.tracks.map(\.id))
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
                onPlayNext: { playNextWholeAlbum() },
                onPlayLater: { addWholeAlbumToQueue() })
            if playlistActions != nil { Divider() }
            if let playlistActions {
                AddToPlaylistMenu(actions: playlistActions, tracks: album.tracks)
            }
        }
    }

    private var compactHeader: some View {
        AlbumCompactHeader(
            album: album, gutter: gutter, onArtist: onArtist,
            onPlay: { playWholeAlbum() },
            onArtistFocusChange: { focused in
                if focused {
                    persistFocus(.artistCredit)
                } else {
                    scheduleFocusSyncFromResponder()
                }
            })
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
            expands: false,
            action: { onArtist(album.albumArtist) },
            onFocusChange: { focused in
                if focused {
                    persistFocus(.artistCredit)
                } else {
                    scheduleFocusSyncFromResponder()
                }
            })
        .background(AlbumFocusTargetView(target: .artistCredit))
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
            playWholeAlbum()
        }
        .background(AlbumFocusTargetView(target: .play))
        .accessibilityIdentifier("album-play-button")
    }

    @ViewBuilder
    private func shuffleAction(_ plan: AlbumHeaderPlan) -> some View {
        CollectionActionWord("shuffle", height: plan.actionHeight, fontSize: plan.secondaryFontSize, accessibilityID: "album-shuffle-button") {
            shuffleWholeAlbum()
        }
        .background(AlbumFocusTargetView(target: .shuffle))
    }

    @ViewBuilder
    private func addQueueAction(_ plan: AlbumHeaderPlan) -> some View {
        CollectionActionWord(
            "add to queue", height: plan.actionHeight, fontSize: plan.secondaryFontSize,
            accessibilityID: "album-add-queue-button"
        ) {
            addWholeAlbumToQueue()
        }
        .background(AlbumFocusTargetView(target: .addToQueue))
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
            .background(AlbumFocusTargetView(target: .addToPlaylist))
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
    var onArtistFocusChange: (Bool) -> Void = { _ in }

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
                expands: false,
                action: { onArtist(album.albumArtist) },
                onFocusChange: onArtistFocusChange
            )
            .background(AlbumFocusTargetView(target: .artistCredit))
            .frame(maxWidth: 220, alignment: .leading)
            .layoutPriority(1)
            .accessibilityIdentifier("album-compact-artist-button")
            ResonantButton("Play", variant: .primary, size: .s, action: onPlay)
                .layoutPriority(1)
        }
        .padding(.horizontal, gutter)
        .frame(height: ResonantDetailLayout.compactHeaderHeight)
        .background(ResonantColors.paper)
        .overlay(alignment: .bottom) {
            Rectangle().fill(ResonantColors.ink4).frame(height: 1)
        }
    }
}
