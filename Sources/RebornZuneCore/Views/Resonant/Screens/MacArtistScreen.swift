import AppKit
import SwiftUI

struct MacArtistScreen: View {
    let artist: Artist
    let library: ResonantLibrary
    let spacing: ResonantSpacing
    let engine: PlaybackEngine
    let router: ResonantRouter
    let onAlbum: (Album) -> Void
    let playlistActions: PlaylistActions?
    let trackAvailability: ((Music) async -> TrackAvailability)?

    @State private var trackInteraction = ResonantTrackInteractionState()
    @State private var availabilityByTrackID: [String: TrackAvailability] = [:]
    @State private var availabilityLoader: TrackAvailabilityLoader
    @State private var pivot: ArtistDetailPivot
    @State private var position: Double
    @State private var gesture: ArtistPivotGesture?
    @State private var settleTask: Task<Void, Never>?
    @State private var scrollPosition: ScrollPosition
    @State private var focusedOptionsTrackID: String?
    @State private var focusRequest: UInt = 0
    @State private var visibleScrollOffset: CGFloat
    @State private var transition: ArtistPivotTransition?
    @State private var albumTopRequest: UInt = 0
    @State private var gestureInput = ArtistGestureInput()
    @FocusState private var focusedPivot: ArtistDetailPivot?
    @FocusState private var shuffleFocused: Bool
    @State private var focusedTrackID: String?
    @FocusState private var focusedAlbumID: String?
    @Environment(\.resonantWindowSize) private var windowSize
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    private var reduceMotion: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.environment["REBORN_ZUNE_DEBUG_REDUCE_MOTION"] == "1" { return true }
        #endif
        return systemReduceMotion
    }

    init(
        artist: Artist,
        library: ResonantLibrary,
        spacing: ResonantSpacing,
        engine: PlaybackEngine,
        router: ResonantRouter,
        onAlbum: @escaping (Album) -> Void,
        playlistActions: PlaylistActions?,
        trackAvailability: ((Music) async -> TrackAvailability)? = nil
    ) {
        self.artist = artist
        self.library = library
        self.spacing = spacing
        self.engine = engine
        self.router = router
        self.onAlbum = onAlbum
        self.playlistActions = playlistActions
        self.trackAvailability = trackAvailability
        _availabilityLoader = State(initialValue: TrackAvailabilityLoader())
        let restored = router.artistDetailState(for: artist.name)
        _pivot = State(initialValue: restored.pivot)
        _position = State(initialValue: restored.pivot.index)
        let offset = restored.pivot == .songs
            ? restored.songsScrollOffset : restored.albumsScrollOffset
        _scrollPosition = State(initialValue: ScrollPosition(
            point: CGPoint(x: 0, y: offset)))
        _visibleScrollOffset = State(initialValue: offset)
    }

    private var tracks: [Music] { artist.albums.flatMap(\.tracks) }
    private var releases: [Album] {
        artist.albums.sorted { ($0.year ?? Int.min) > ($1.year ?? Int.min) }
    }
    private var metrics: CollectionDetailMetrics { CollectionDetailMetrics(windowSize: windowSize) }
    private var cover: CoverArt.Entry? { CollectionDetailPresentation.newestArtistCover(for: artist) }
    private var panelWidth: CGFloat { max(0, windowSize.width - metrics.gutter * 2) }
    private var titleWidth: CGFloat {
        max(80, panelWidth - (cover == nil ? 0 : metrics.artSize + 36))
    }
    var body: some View {
        ZStack {
            CollectionDetailBackground(cover: cover)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        panels(proxy: proxy)
                    }
                    .frame(width: panelWidth, alignment: .leading)
                    .padding(.horizontal, metrics.gutter)
                    .padding(.bottom, 24)
                }
                .scrollPosition($scrollPosition)
                .coordinateSpace(name: ArtistGestureExclusion.coordinateSpace)
                .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y }) { _, offset in
                    visibleScrollOffset = offset
                    if transition == nil { saveScrollOffset(offset) }
                }
                .onChange(of: albumTopRequest) { _, _ in
                    scrollPosition = ScrollPosition(id: "artist-header-albums", anchor: .top)
                }
                .background(ArtistPivotScrollMonitor(
                    input: gestureInput,
                    windowSize: windowSize,
                    panelWidth: panelWidth,
                    current: { pivot },
                    onBegin: beginGesture,
                    onChange: updateGesture,
                    onEnd: { settle(to: $0) },
                    onCancel: cancelGesture
                ))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onPreferenceChange(ArtistGestureExclusionRegionsKey.self) { gestureInput.regions = $0 }
        .onChange(of: windowSize) { _, _ in
            settleTask?.cancel()
            ArtistPivotMotion.cancelUnlockedGesture(position: &position, pivot: pivot, gesture: &gesture)
            finishTransitionScrollPosition()
        }
        .onDisappear {
            availabilityLoader.cancel()
            settleTask?.cancel()
            saveScrollOffset(visibleScrollOffset)
            persistDetailState()
        }
        .onChange(of: focusedTrackID) { _, value in
            if let value {
                focusedAlbumID = nil
                if focusedOptionsTrackID != value {
                    focusedOptionsTrackID = nil
                    persistFocus(.track(value))
                }
            }
        }
        .onChange(of: focusedAlbumID) { _, value in
            if let value {
                focusedTrackID = nil
                focusedOptionsTrackID = nil
                persistFocus(.album(value))
            }
        }
        .task(id: artist.id) {
            let restored = router.artistDetailState(for: artist.name)
            pivot = restored.pivot
            position = restored.pivot.index
            visibleScrollOffset = restored.pivot == .songs
                ? restored.songsScrollOffset : restored.albumsScrollOffset
            scrollPosition = ScrollPosition(point: CGPoint(
                x: 0,
                y: restored.pivot == .songs ? restored.songsScrollOffset : restored.albumsScrollOffset))
            trackInteraction = restored.trackInteraction
            await Task.yield()
            restoreFocus(restored.focusedTarget ?? restored.focusedAlbumID.map { .album($0) })
        }
        .task(id: tracks.map(\.id)) {
            guard let trackAvailability else {
                availabilityLoader.cancel()
                availabilityByTrackID = [:]
                return
            }
            availabilityByTrackID = [:]
            availabilityLoader.start(tracks: tracks, provider: trackAvailability) { track, value in
                availabilityByTrackID[track.id] = value
            }
        }
    }

    private func header(proxy: ScrollViewProxy, panel: ArtistDetailPivot) -> some View {
        HStack(alignment: .center, spacing: 36) {
            VStack(alignment: .leading, spacing: 0) {
                CollectionDetailTitle(text: artist.name, metrics: metrics, maxWidth: titleWidth)
                Spacer(minLength: 0)
                Text(CollectionDetailPresentation.artistMetadata(artist: artist))
                    .font(ResonantFont.display(metrics.gutter == 56 ? 24 : 20, weight: .regular))
                    .foregroundColor(CollectionTrackRowLayout.secondaryColor.color)
                    .lineLimit(1)
                    .padding(.bottom, 12)
                HStack(spacing: 0) {
                    HStack(spacing: 26) {
                        pivotButton(.songs, panel: panel, proxy: proxy)
                        pivotButton(.albums, panel: panel, proxy: proxy)
                    }
                    .padding(.trailing, 24)
                    ResonantHeroButton(title: "shuffle", primary: true, height: metrics.actionHeight) {
                        persistFocus(.shuffle)
                        engine.shuffleArtist(tracks)
                    }
                    .disabled(tracks.isEmpty)
                    .artistGestureExcluded()
                    .focused($shuffleFocused)
                    .onChange(of: shuffleFocused) { _, focused in
                        if focused { persistFocus(.shuffle) }
                    }
                    .accessibilityIdentifier("artist-shuffle-button")
                }
                .frame(height: metrics.actionHeight)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let cover {
                CoverArt(entry: cover, castsShadow: false)
                    .frame(width: metrics.artSize, height: metrics.artSize)
                    .accessibilityLabel("Cover of the newest available release by \(artist.name)")
                    .accessibilityIdentifier("artist-cover")
            }
        }
        .frame(height: metrics.headerHeight)
        .padding(.top, metrics.spaceBeforeHeader)
        .padding(.bottom, metrics.spaceAfterHeader)
        .id("artist-header-\(panel.rawValue)")
        .accessibilityIdentifier("artist-hero-header")
    }

    private func pivotButton(
        _ value: ArtistDetailPivot,
        panel: ArtistDetailPivot,
        proxy: ScrollViewProxy
    ) -> some View {
        Button(value.rawValue) { settle(to: value) }
            .buttonStyle(.plain)
            .font(ResonantFont.display(metrics.secondaryPivotSize, weight: .light))
            .tracking(metrics.secondaryPivotSize * -0.01)
            .foregroundColor(pivot == value ? ResonantColors.ink : ResonantColors.ink.opacity(0.55))
            .frame(height: 44)
            .contentShape(Rectangle())
            .artistGestureExcluded()
            .focused($focusedPivot, equals: value)
            .focusEffectDisabled()
            .resonantFocusRing(visible: focusedPivot == value)
            .onKeyPress(.leftArrow) {
                focusedPivot = .songs
                settle(to: .songs)
                return .handled
            }
            .onKeyPress(.rightArrow) {
                focusedPivot = .albums
                settle(to: .albums)
                return .handled
            }
            .resonantKeyboardActivation { settle(to: value) }
            .onChange(of: focusedPivot) { _, focused in
                if let focused {
                    focusedTrackID = nil
                    focusedAlbumID = nil
                    focusedOptionsTrackID = nil
                    proxy.scrollTo("artist-header-\(panel.rawValue)", anchor: .top)
                    persistFocus(.pivot(focused))
                }
            }
            .accessibilityLabel("Show \(value.rawValue) by \(artist.name)")
            .accessibilityHint("Use Left or Right Arrow to switch between songs and albums.")
            .accessibilityAddTraits(pivot == value ? .isSelected : [])
            .accessibilityIdentifier("artist-pivot-\(value.rawValue)")
    }

    private func panels(proxy: ScrollViewProxy) -> some View {
        let transitioning = abs(position - pivot.index) > 0.001 || gesture?.axis == .horizontal
        return ZStack(alignment: .topLeading) {
            if transitioning || pivot == .songs {
                songPanel(proxy: proxy)
                    .frame(width: panelWidth, alignment: .leading)
                    .offset(
                        x: -CGFloat(position) * (panelWidth + 40),
                        y: panelVerticalOffset(for: .songs))
                    .allowsHitTesting(pivot == .songs && !transitioning)
                    .accessibilityHidden(pivot != .songs || transitioning)
            }
            if transitioning || pivot == .albums {
                albumPanel(proxy: proxy)
                    .frame(width: panelWidth, alignment: .leading)
                    .offset(
                        x: (1 - CGFloat(position)) * (panelWidth + 40),
                        y: panelVerticalOffset(for: .albums))
                    .allowsHitTesting(pivot == .albums && !transitioning)
                    .accessibilityHidden(pivot != .albums || transitioning)
            }
        }
        .frame(width: panelWidth, alignment: .leading)
        .clipped()
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 5, coordinateSpace: .local)
                .onChanged { value in
                    if gestureInput.mouseSequenceExcluded { return }
                    if gesture == nil { beginGesture() }
                    updateGesture(value.translation.width, value.translation.height)
                }
                .onEnded { _ in
                    guard let gesture else { return }
                    guard gesture.axis == .horizontal else {
                        ArtistPivotMotion.cancelUnlockedGesture(
                            position: &position, pivot: pivot, gesture: &self.gesture)
                        transition = nil
                        return
                    }
                    settle(to: gesture.releaseTarget)
                }
        )
        .accessibilityIdentifier("artist-pivot-panels")
    }

    private func songPanel(proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header(proxy: proxy, panel: .songs)
            songRows
        }
    }

    private func albumPanel(proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header(proxy: proxy, panel: .albums)
            albumGrid
        }
    }

    private var songRows: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
                ResonantTrackRow(
                    variant: .artist,
                    number: index + 1,
                    track: track,
                    coverEntry: coverEntry(for: track),
                    playing: engine.currentItem?.id == track.id,
                    selected: trackInteraction.selectedTrackIDs.contains(track.id),
                    disabled: availabilityByTrackID[track.id] == .missing,
                    playlistActions: playlistActions,
                    onPlay: { play(track, at: index) },
                    onSelect: { select(track.id) },
                    onPlayNext: { engine.playNext(track) },
                    onPlayLater: { engine.playLater(track) },
                    onOpenAlbum: album(for: track).map { album in { onAlbum(album) } },
                    optionsFocusRequest: focusedOptionsTrackID == track.id ? focusRequest : 0,
                    onOptionsFocusChange: { focused in
                        if focused {
                            if focusedTrackID != track.id { focusedTrackID = nil }
                            focusedOptionsTrackID = track.id
                            persistFocus(.options(track.id))
                        } else if focusedTrackID == track.id {
                            focusedOptionsTrackID = nil
                            persistFocus(.track(track.id))
                        }
                    },
                    rowFocusRequest: focusedTrackID == track.id
                        && focusedOptionsTrackID != track.id ? focusRequest : 0,
                    onRowFocusChange: { focused in
                        if focused {
                            if focusedOptionsTrackID != track.id { focusedOptionsTrackID = nil }
                            focusedTrackID = track.id
                            focusedAlbumID = nil
                            persistFocus(.track(track.id))
                        } else if focusedTrackID == track.id
                                    && focusedOptionsTrackID != track.id {
                            focusedTrackID = nil
                        }
                    }
                )
                .id(track.id)
                .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                    moveTrackFocus(from: track.id, key: press.key)
                }
            }
        }
        .accessibilityIdentifier("artist-songs-panel")
    }

    private var albumGrid: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: metrics.gutter == 56 ? 216 : 152), spacing: 24)],
            spacing: 32
        ) {
            ForEach(releases) { album in
                Button(action: { openAlbum(album) }) {
                    VStack(alignment: .leading, spacing: 8) {
                        CoverArt(entry: coverEntry(for: album), castsShadow: false)
                            .aspectRatio(1, contentMode: .fit)
                        Text(album.title)
                            .font(ResonantFont.display(metrics.gutter == 56 ? 25 : 21, weight: .regular))
                            .lineLimit(1)
                            .help(album.title)
                        if let year = album.year {
                            Text(String(year))
                                .font(ResonantFont.display(17, weight: .regular))
                                .foregroundColor(CollectionTrackRowLayout.secondaryColor.color)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .artistGestureExcluded()
                .resonantFocusable()
                .resonantKeyboardActivation { openAlbum(album) }
                .focused($focusedAlbumID, equals: album.id)
                .accessibilityLabel("Open album \(album.title)")
                .accessibilityIdentifier("artist-album-\(album.id)")
            }
        }
        .accessibilityIdentifier("artist-albums-panel")
    }

    private func openAlbum(_ album: Album) {
        focusedAlbumID = album.id
        persistFocus(.album(album.id))
        onAlbum(album)
    }

    private var currentFocus: DetailFocusTarget? {
        if shuffleFocused { return .shuffle }
        if let focusedPivot { return .pivot(focusedPivot) }
        if let focusedOptionsTrackID { return .options(focusedOptionsTrackID) }
        if let focusedTrackID { return .track(focusedTrackID) }
        if let focusedAlbumID { return .album(focusedAlbumID) }
        return nil
    }

    private func persistFocus(_ target: DetailFocusTarget) {
        router.updateArtistDetailState(for: artist.name) { $0.focusedTarget = target }
    }

    private func persistDetailState() {
        router.updateArtistDetailState(for: artist.name) {
            if let currentFocus { $0.focusedTarget = currentFocus }
        }
    }

    private func persistSelection() {
        router.updateArtistDetailState(for: artist.name) {
            $0.trackInteraction = trackInteraction
        }
    }

    private func restoreFocus(_ target: DetailFocusTarget?) {
        switch target {
        case .track(let id):
            focusedTrackID = id
            focusRequest &+= 1
        case .options(let id):
            focusedOptionsTrackID = id
            focusRequest &+= 1
        case .album(let id):
            focusedAlbumID = id
        case .pivot(let value):
            focusedPivot = value
        case .shuffle:
            shuffleFocused = true
        case .play, .addSongs, .addToQueue, .editPlaylist, .artistCredit, .addToPlaylist, nil:
            break
        }
    }

    private func play(_ track: Music, at index: Int) {
        trackInteraction.handle(.returnKey, trackID: track.id, orderedTrackIDs: tracks.map(\.id))
        persistSelection()
        engine.setQueue(tracks, startingAt: index)
        engine.play()
    }

    private func select(_ trackID: String) {
        let event = ResonantTrackInteractionState.clickEvent(
            modifiers: NSApp.currentEvent?.modifierFlags.union(NSEvent.modifierFlags) ?? NSEvent.modifierFlags)
        trackInteraction.handle(event, trackID: trackID, orderedTrackIDs: tracks.map(\.id))
        focusedOptionsTrackID = nil
        focusedTrackID = trackID
        focusRequest &+= 1
        persistSelection()
        router.updateArtistDetailState(for: artist.name) { $0.takeSelectionFocus(trackID) }
    }

    private func moveTrackFocus(from trackID: String, key: KeyEquivalent) -> KeyPress.Result {
        let ids = tracks.map(\.id)
        guard let index = ids.firstIndex(of: trackID) else { return .ignored }
        let destination = min(max(0, index + (key == .upArrow ? -1 : 1)), ids.count - 1)
        focusedTrackID = ids[destination]
        focusRequest &+= 1
        trackInteraction.handle(.singleClick, trackID: ids[destination])
        persistSelection()
        return .handled
    }

    private func album(for track: Music) -> Album? {
        artist.albums.first { $0.tracks.contains(where: { $0.id == track.id }) }
    }

    private func coverEntry(for track: Music) -> CoverArt.Entry? {
        album(for: track).map(coverEntry(for:))
    }

    private func coverEntry(for album: Album) -> CoverArt.Entry {
        if let usable = CollectionDetailPresentation.usableCover(for: album) { return usable }
        let entry = album.coverEntry
        return CoverArt.Entry(
            seed: entry.seed, palette: entry.palette, monogram: entry.monogram,
            catalogTag: nil, artworkData: nil)
    }

    private func beginGesture() {
        settleTask?.cancel()
        transition = ArtistPivotTransition(start: pivot, startOffset: visibleScrollOffset)
        gesture = ArtistPivotGesture(start: pivot)
    }

    private func updateGesture(_ horizontal: CGFloat, _ vertical: CGFloat) {
        guard gesture != nil else { return }
        let axis = gesture?.update(
            horizontal: horizontal, vertical: vertical, panelWidth: panelWidth)
        guard axis == .horizontal else { return }
        settleTask?.cancel()
        if transition == nil {
            transition = ArtistPivotTransition(start: pivot, startOffset: visibleScrollOffset)
        }
        restoreTransitionScrollPosition()
        if reduceMotion {
            position = pivot.index
        } else if let gesture {
            position = gesture.position
        }
    }

    private func cancelGesture() {
        gesture?.cancel()
        settle(to: pivot)
    }

    private func settle(to target: ArtistDetailPivot) {
        let from = position
        if transition == nil {
            transition = ArtistPivotTransition(start: pivot, startOffset: visibleScrollOffset)
        }
        restoreTransitionScrollPosition()
        gesture = nil
        settleTask?.cancel()
        pivot = target
        router.updateArtistDetailState(for: artist.name) { $0.beginPivotTransition(to: target) }
        guard from != target.index else {
            position = target.index
            finishTransitionScrollPosition()
            return
        }
        if reduceMotion {
            position = target.index
            finishTransitionScrollPosition()
            return
        }
        settleTask = Task { @MainActor in
            let start = ContinuousClock.now
            while !Task.isCancelled {
                let duration = start.duration(to: .now).components
                let elapsed = Double(duration.seconds) + Double(duration.attoseconds) / 1e18
                position = ArtistPivotMotion.position(
                    from: from, to: target.index, elapsed: elapsed, reduceMotion: reduceMotion)
                restoreTransitionScrollPosition()
                if elapsed >= ArtistPivotMotion.settleDuration {
                    finishTransitionScrollPosition()
                    return
                }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    private func saveScrollOffset(_ offset: CGFloat) {
        router.updateArtistDetailState(for: artist.name) {
            if pivot == .songs {
                $0.songsScrollOffset = offset
                $0.songsVisibleTrackID = visibleTrackID(for: offset)
            } else {
                $0.albumsScrollOffset = offset
            }
        }
    }

    private func visibleTrackID(for offset: CGFloat) -> String? {
        guard !tracks.isEmpty else { return nil }
        let listTop = metrics.spaceBeforeHeader + metrics.headerHeight + metrics.spaceAfterHeader
        let index = max(0, min(tracks.count - 1, Int((offset - listTop) / 56)))
        return tracks[index].id
    }

    private func panelVerticalOffset(for panel: ArtistDetailPivot) -> CGFloat {
        guard let transition else { return 0 }
        return transition.verticalOffset(
            for: panel,
            songsOffset: router.artistDetailState(for: artist.name).songsScrollOffset)
    }

    private func restoreTransitionScrollPosition() {
        guard let transition else { return }
        scrollPosition = ScrollPosition(point: CGPoint(x: 0, y: transition.startOffset))
    }

    private func finishTransitionScrollPosition() {
        let start = transition?.start ?? pivot
        let state = router.artistDetailState(for: artist.name)
        let targetOffset = pivot == .songs ? state.songsScrollOffset : state.albumsScrollOffset
        let finalOffset = ArtistPivotGesture(start: start).finalScrollOffset(
            startOffset: transition?.startOffset ?? visibleScrollOffset,
            targetOffset: targetOffset,
            target: pivot)
        scrollPosition = ScrollPosition(point: CGPoint(x: 0, y: finalOffset))
        visibleScrollOffset = finalOffset
        router.updateArtistDetailState(for: artist.name) {
            if pivot == .songs {
                $0.songsScrollOffset = finalOffset
                $0.songsVisibleTrackID = visibleTrackID(for: finalOffset)
            } else {
                $0.albumsScrollOffset = finalOffset
            }
        }
        transition = nil
        if start == .songs && pivot == .albums { albumTopRequest &+= 1 }
    }
}

private struct ArtistPivotScrollMonitor: NSViewRepresentable {
    let input: ArtistGestureInput
    let windowSize: CGSize
    let panelWidth: CGFloat
    let current: () -> ArtistDetailPivot
    let onBegin: () -> Void
    let onChange: (CGFloat, CGFloat) -> Void
    let onEnd: (ArtistDetailPivot) -> Void
    let onCancel: () -> Void

    final class Coordinator {
        var monitor: Any?
        weak var view: NSView?
        var state = ArtistPivotScrollState()
        var panelWidth: CGFloat = 0
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.view = view
        context.coordinator.panelWidth = panelWidth
        input.view = view
        input.updateWindowSize(windowSize) { context.coordinator.state.cancelForResize() }
        install(context.coordinator)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.view = view
        context.coordinator.panelWidth = panelWidth
        input.view = view
        input.updateWindowSize(windowSize) { context.coordinator.state.cancelForResize() }
    }

    private func install(_ coordinator: Coordinator) {
        coordinator.monitor = NSEvent.addLocalMonitorForEvents(
            matching: [.scrollWheel, .leftMouseDown, .leftMouseUp]
        ) { [self] event in
            if event.type == .leftMouseUp {
                input.mouseUp()
                return event
            }
            guard let view = coordinator.view,
                  let window = view.window,
                  event.window == window else { return event }
            if event.type == .leftMouseDown {
                input.mouseDown(at: event.locationInWindow, in: window)
                return event
            }
            guard event.momentumPhase == [] else { return event }
            if let axis = coordinator.state.finish(
                phase: event.phase, onCancel: onCancel, onEnd: onEnd) {
                return axis == .horizontal ? nil : event
            }
            guard event.hasPreciseScrollingDeltas else { return event }
            let location = view.convert(event.locationInWindow, from: nil)
            if event.phase == .began {
                coordinator.state.begin(
                    excluded: !ArtistGestureExclusion.allows(
                        in: window, at: event.locationInWindow, regions: input.regions,
                        coordinateView: view),
                    start: current())
            } else if coordinator.state.canBegin {
                guard view.bounds.contains(location) else { return event }
                coordinator.state.begin(
                    excluded: !ArtistGestureExclusion.allows(
                        in: window, at: event.locationInWindow, regions: input.regions,
                        coordinateView: view),
                    start: current())
            }
            if coordinator.state.isExcluded { return event }
            let axis = coordinator.state.update(
                horizontal: event.scrollingDeltaX,
                vertical: event.scrollingDeltaY,
                panelWidth: coordinator.panelWidth,
                onBegin: onBegin
            )
            guard axis != .vertical else { return event }
            if coordinator.state.didBeginHorizontal {
                onChange(coordinator.state.horizontal, coordinator.state.vertical)
            }
            return axis == .horizontal ? nil : event
        }
    }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        if let monitor = coordinator.monitor { NSEvent.removeMonitor(monitor) }
    }
}
