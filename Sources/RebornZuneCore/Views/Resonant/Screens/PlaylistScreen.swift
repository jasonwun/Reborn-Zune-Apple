import AppKit
import Foundation
import SwiftUI
import SwiftData
import UniformTypeIdentifiers

enum PlaylistInsertionEdge {
    case top
    case bottom

    var alignment: Alignment { self == .top ? .top : .bottom }
}

struct PlaylistInsertionTarget: Equatable {
    let entryID: String
    let edge: PlaylistInsertionEdge
}

struct PlaylistDragState {
    private(set) var activeDragEntryID: String?
    private(set) var insertionTarget: PlaylistInsertionTarget?

    mutating func dropEntered(entryID: String, locationY: CGFloat, rowHeight: CGFloat) {
        activeDragEntryID = entryID
        dropUpdated(entryID: entryID, locationY: locationY, rowHeight: rowHeight)
    }

    mutating func dropUpdated(entryID: String, locationY: CGFloat, rowHeight: CGFloat) {
        guard activeDragEntryID != nil else { return }
        insertionTarget = PlaylistInsertionTarget(
            entryID: entryID,
            edge: PlaylistInsertionPolicy.edge(locationY: locationY, rowHeight: rowHeight)
        )
    }

    mutating func dropExited(entryID: String) {
        guard activeDragEntryID == entryID else { return }
        performDrop()
    }

    mutating func performDrop() {
        activeDragEntryID = nil
        insertionTarget = nil
    }
}

enum PlaylistInsertionPolicy {
    static func edge(locationY: CGFloat, rowHeight: CGFloat) -> PlaylistInsertionEdge {
        locationY < rowHeight / 2 ? .top : .bottom
    }

    static func destination(sourceIndex: Int, targetIndex: Int, edge: PlaylistInsertionEdge) -> Int {
        let proposed = targetIndex + (edge == .bottom ? 1 : 0)
        return sourceIndex < proposed ? proposed - 1 : proposed
    }

    static func keyboardDestination(sourceIndex: Int, itemCount: Int, offset: Int) -> Int? {
        let destination = sourceIndex + offset
        guard sourceIndex >= 0, sourceIndex < itemCount,
              destination >= 0, destination < itemCount else { return nil }
        return destination
    }

    static func storageDestination(
        visibleDestination: Int,
        visibleEntries: [PlaylistResolvedEntry],
        orderedEntries: [StoredPlaylistEntry]
    ) -> Int? {
        guard visibleEntries.indices.contains(visibleDestination) else { return nil }
        let targetID = visibleEntries[visibleDestination].id
        return orderedEntries.firstIndex { $0.entryID == targetID }
    }
}

enum PlaylistPlaybackMarker {
    static func playingEntryID(
        entries: [PlaylistResolvedEntry],
        currentSourceEntryID: UUID?,
        currentTrackID: String?
    ) -> UUID? {
        if let currentSourceEntryID, entries.contains(where: { $0.id == currentSourceEntryID }) {
            return currentSourceEntryID
        }
        guard let currentTrackID else { return nil }
        let matches = entries.filter { $0.track.id == currentTrackID }
        return matches.count == 1 ? matches[0].id : nil
    }
}

enum PlaylistEntryFocus {
    static func matches(_ focusedID: String?, entry: PlaylistResolvedEntry) -> Bool {
        focusedID == entry.id.uuidString
    }

    static func entry(
        withID id: String,
        entries: [PlaylistResolvedEntry]
    ) -> PlaylistResolvedEntry? {
        entries.first { $0.id.uuidString == id }
    }

    static func shouldClearOptions(
        focusedEntryID: String,
        focusedOptionsEntryID: String?
    ) -> Bool {
        focusedOptionsEntryID != focusedEntryID
    }
}

public struct PlaylistScreen: View {
    let playlist: StoredPlaylist
    let library: ResonantLibrary
    let spacing: ResonantSpacing
    let engine: PlaybackEngine
    let router: ResonantRouter
    let focusRequestID: UInt
    let isPresentingSheet: Bool
    let playlistActions: PlaylistActions?
    let onAddTracks: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void
    let onRemoveEntry: (StoredPlaylist, StoredPlaylistEntry) -> Void
    let onMoveEntry: (StoredPlaylist, StoredPlaylistEntry, Int) -> Void
    let onOpenAlbum: (Album) -> Void
    let onOpenArtist: (String) -> Void
    let trackAvailability: ((Music) async -> TrackAvailability)?

    @State private var trackInteraction = ResonantTrackInteractionState()
    @State private var availabilityByTrackID: [String: TrackAvailability] = [:]
    @State private var availabilityLoader: TrackAvailabilityLoader
    @State private var dragState = PlaylistDragState()
    @State private var scrollPosition: ScrollPosition
    @State private var scrollOffset: CGFloat
    @State private var focusedOptionsEntryID: String?
    @State private var focusRequest: UInt = 0
    @State private var editFocusRequest: UInt = 0
    @State private var editFocused = false
    @State private var focusedEntryID: String?
    @FocusState private var playFocused: Bool
    @FocusState private var addTracksFocused: Bool
    @FocusState private var addQueueFocused: Bool
    @Environment(\.modelContext) private var modelContext
    @Environment(\.resonantWindowSize) private var windowSize

    public init(playlist: StoredPlaylist,
                library: ResonantLibrary,
                spacing: ResonantSpacing,
                engine: PlaybackEngine,
                router: ResonantRouter = ResonantRouter(),
                focusRequestID: UInt = 0,
                isPresentingSheet: Bool = false,
                playlistActions: PlaylistActions? = nil,
                onAddTracks: @escaping () -> Void = {},
                onRename: @escaping () -> Void = {},
                onDelete: @escaping () -> Void = {},
                onRemoveEntry: @escaping (StoredPlaylist, StoredPlaylistEntry) -> Void = { _, _ in },
                onMoveEntry: @escaping (StoredPlaylist, StoredPlaylistEntry, Int) -> Void = { _, _, _ in },
                onOpenAlbum: @escaping (Album) -> Void = { _ in },
                onOpenArtist: @escaping (String) -> Void = { _ in },
                trackAvailability: ((Music) async -> TrackAvailability)? = nil) {
        self.playlist = playlist
        self.library = library
        self.spacing = spacing
        self.engine = engine
        self.router = router
        let restored = router.playlistDetailState(for: playlist.id.uuidString)
        _scrollPosition = State(initialValue: ScrollPosition(
            point: CGPoint(x: 0, y: restored.scrollOffset)))
        _scrollOffset = State(initialValue: restored.scrollOffset)
        self.focusRequestID = focusRequestID
        self.isPresentingSheet = isPresentingSheet
        self.playlistActions = playlistActions
        self.onAddTracks = onAddTracks
        self.onRename = onRename
        self.onDelete = onDelete
        self.onRemoveEntry = onRemoveEntry
        self.onMoveEntry = onMoveEntry
        self.onOpenAlbum = onOpenAlbum
        self.onOpenArtist = onOpenArtist
        self.trackAvailability = trackAvailability
        _availabilityLoader = State(initialValue: TrackAvailabilityLoader())
    }

    private var store: PlaylistStore { PlaylistStore(modelContext: modelContext) }
    private var libraryTracks: [Music] { library.albums.flatMap(\.tracks) }
    private var resolvedEntries: [PlaylistResolvedEntry] {
        store.resolvedEntries(for: playlist, tracks: libraryTracks)
    }
    private var resolvedTracks: [Music] { resolvedEntries.map(\.track) }
    private var coverEntries: [CoverArt.Entry] {
        CollectionDetailPresentation.playlistCovers(tracks: resolvedTracks, albums: library.albums)
    }
    private var backgroundCover: CoverArt.Entry? { coverEntries.first }
    private var metrics: CollectionDetailMetrics { CollectionDetailMetrics(windowSize: windowSize) }
    private var titleWidth: CGFloat {
        max(80, windowSize.width - metrics.gutter * 2
            - (coverEntries.isEmpty ? 0 : metrics.artSize + 36))
    }
    public var body: some View {
        let entries = resolvedEntries
        let currentPlayingEntryID = PlaylistPlaybackMarker.playingEntryID(
            entries: entries,
            currentSourceEntryID: engine.currentSourceEntryID,
            currentTrackID: engine.currentItem?.id)
        return ZStack {
            CollectionDetailBackground(cover: backgroundCover)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        heroHeader(proxy: proxy)
                            .id("playlist-header")
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, resolved in
                            playlistRow(
                                index: index, resolved: resolved,
                                playing: currentPlayingEntryID == resolved.id, proxy: proxy)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, metrics.gutter)
                    .padding(.bottom, 24)
                }
                .scrollPosition($scrollPosition)
                .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y }) { _, offset in
                    scrollOffset = offset
                    persistState()
                }
            }
        }
        .onChange(of: focusRequestID) { _, _ in
            if resolvedTracks.isEmpty { addTracksFocused = true }
            else { playFocused = true }
        }
        .onChange(of: isPresentingSheet) { _, presenting in
            guard !presenting else { return }
            let target = router.playlistDetailState(for: playlist.id.uuidString).focusedTarget
            DispatchQueue.main.async { restoreFocus(target) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .onDisappear {
            availabilityLoader.cancel()
            persistState()
        }
        .onChange(of: focusedEntryID) { _, value in
            if let value, PlaylistEntryFocus.shouldClearOptions(
                focusedEntryID: value, focusedOptionsEntryID: focusedOptionsEntryID) {
                focusedOptionsEntryID = nil
                persistFocus(.track(value))
            }
        }
        .onChange(of: playFocused) { _, value in if value { persistFocus(.play) } }
        .onChange(of: addTracksFocused) { _, value in if value { persistFocus(.addSongs) } }
        .onChange(of: addQueueFocused) { _, value in if value { persistFocus(.addToQueue) } }
        .onChange(of: editFocused) { _, value in if value { persistFocus(.editPlaylist) } }
        .task(id: playlist.id) {
            let restored = router.playlistDetailState(for: playlist.id.uuidString)
            trackInteraction = restored.trackInteraction
            scrollOffset = restored.scrollOffset
            scrollPosition = ScrollPosition(point: CGPoint(x: 0, y: restored.scrollOffset))
            await Task.yield()
            restoreFocus(restored.focusedTarget)
        }
        .task(id: resolvedTracks.map(\.id)) {
            guard let trackAvailability else {
                availabilityLoader.cancel()
                availabilityByTrackID = [:]
                return
            }
            availabilityByTrackID = [:]
            availabilityLoader.start(tracks: resolvedTracks, provider: trackAvailability) { track, value in
                availabilityByTrackID[track.id] = value
            }
        }
    }

    private func playlistRow(
        index: Int,
        resolved: PlaylistResolvedEntry,
        playing: Bool,
        proxy: ScrollViewProxy
    ) -> some View {
        ResonantTrackRow(
            variant: .playlist,
            number: index + 1,
            track: resolved.track,
            interactionID: resolved.id.uuidString,
            coverEntry: album(for: resolved.track).map(rowCover(for:)),
            playing: playing,
            selected: trackInteraction.selectedTrackIDs.contains(resolved.id.uuidString),
            disabled: availabilityByTrackID[resolved.track.id] == .missing,
            playlistActions: playlistActions,
            onPlay: {
                trackInteraction.handle(.returnKey, trackID: resolved.id.uuidString)
                persistSelection()
                engine.setQueue(
                    resolvedTracks, startingAt: index,
                    sourceEntryIDs: resolvedEntries.map(\.id))
                engine.play()
            },
            onSelect: { select(resolved.id.uuidString) },
            onPlayNext: { engine.playNext(resolved.track, sourceEntryID: resolved.id) },
            onPlayLater: { engine.playLater(resolved.track, sourceEntryID: resolved.id) },
            onRemove: { onRemoveEntry(playlist, resolved.entry) },
            onOpenAlbum: album(for: resolved.track).map { album in { onOpenAlbum(album) } },
            onOpenArtist: {
                guard let artist = resolved.track.albumArtist ?? resolved.track.artist else { return }
                onOpenArtist(artist)
            },
            optionsFocusRequest: PlaylistEntryFocus.matches(
                focusedOptionsEntryID, entry: resolved) ? focusRequest : 0,
            onOptionsFocusChange: { focused in
                if focused {
                    if focusedEntryID != resolved.id.uuidString { focusedEntryID = nil }
                    focusedOptionsEntryID = resolved.id.uuidString
                    persistFocus(.options(resolved.id.uuidString))
                } else if focusedEntryID == resolved.id.uuidString {
                    focusedOptionsEntryID = nil
                    persistFocus(.track(resolved.id.uuidString))
                }
            },
            rowFocusRequest: focusedEntryID == resolved.id.uuidString
                && focusedOptionsEntryID != resolved.id.uuidString ? focusRequest : 0,
            onRowFocusChange: { focused in
                if focused {
                    if focusedOptionsEntryID != resolved.id.uuidString { focusedOptionsEntryID = nil }
                    focusedEntryID = resolved.id.uuidString
                    persistFocus(.track(resolved.id.uuidString))
                } else if focusedEntryID == resolved.id.uuidString
                            && focusedOptionsEntryID != resolved.id.uuidString {
                    focusedEntryID = nil
                }
            }
        )
        .accessibilityIdentifier("playlist-entry-\(resolved.id.uuidString)")
        .id(resolved.id.uuidString)
        .onKeyPress(keys: [.upArrow, .downArrow]) { press in
            if press.modifiers.contains(.option) {
                return reorderEntry(resolved.id.uuidString, key: press.key, proxy: proxy)
            }
            return moveEntryFocus(from: resolved.id.uuidString, key: press.key, proxy: proxy)
        }
        .overlay(alignment: dragState.insertionTarget?.edge.alignment ?? .top) {
            if dragState.insertionTarget?.entryID == resolved.id.uuidString {
                Rectangle()
                    .fill(ResonantColors.accent)
                    .frame(height: 2)
                    .allowsHitTesting(false)
            }
        }
        .draggable(resolved.id.uuidString)
        .onDrop(of: [.text], delegate: insertionDelegate(for: resolved.id.uuidString, index: index))
    }

    private var currentFocus: DetailFocusTarget? {
        if playFocused { return .play }
        if addTracksFocused { return .addSongs }
        if addQueueFocused { return .addToQueue }
        if editFocused { return .editPlaylist }
        if let focusedOptionsEntryID { return .options(focusedOptionsEntryID) }
        if let focusedEntryID { return .track(focusedEntryID) }
        return nil
    }

    private func persistFocus(_ target: DetailFocusTarget) {
        router.updatePlaylistDetailState(for: playlist.id.uuidString) { $0.focusedTarget = target }
    }

    private func persistState() {
        router.updatePlaylistDetailState(for: playlist.id.uuidString) {
            $0.scrollOffset = scrollOffset
            if let currentFocus { $0.focusedTarget = currentFocus }
        }
    }

    private func persistSelection() {
        router.updatePlaylistDetailState(for: playlist.id.uuidString) {
            $0.trackInteraction = trackInteraction
        }
    }

    private func restoreFocus(_ target: DetailFocusTarget?) {
        switch target {
        case .track(let id):
            focusedEntryID = id
            focusRequest &+= 1
        case .options(let id):
            if PlaylistEntryFocus.entry(withID: id, entries: resolvedEntries) != nil {
                focusedOptionsEntryID = id
            }
            focusRequest &+= 1
        case .play:
            playFocused = true
        case .addSongs:
            addTracksFocused = true
        case .addToQueue:
            addQueueFocused = true
        case .editPlaylist:
            editFocusRequest &+= 1
        case .album, .pivot, .shuffle, .artistCredit, .addToPlaylist, nil:
            break
        }
    }

    private func select(_ entryID: String) {
        let event = ResonantTrackInteractionState.clickEvent(
            modifiers: NSApp.currentEvent?.modifierFlags.union(NSEvent.modifierFlags) ?? NSEvent.modifierFlags)
        trackInteraction.handle(
            event, trackID: entryID, orderedTrackIDs: resolvedEntries.map { $0.id.uuidString })
        focusedOptionsEntryID = nil
        focusedEntryID = entryID
        focusRequest &+= 1
        persistSelection()
        router.updatePlaylistDetailState(for: playlist.id.uuidString) {
            $0.takeSelectionFocus(entryID)
        }
    }

    private func moveEntryFocus(
        from entryID: String,
        key: KeyEquivalent,
        proxy: ScrollViewProxy
    ) -> KeyPress.Result {
        let ids = resolvedEntries.map { $0.id.uuidString }
        guard let index = ids.firstIndex(of: entryID) else { return .ignored }
        let destination = min(max(0, index + (key == .upArrow ? -1 : 1)), ids.count - 1)
        focusedEntryID = ids[destination]
        focusRequest &+= 1
        trackInteraction.handle(.singleClick, trackID: ids[destination])
        persistSelection()
        proxy.scrollTo(ids[destination], anchor: .center)
        return .handled
    }

    private func reorderEntry(
        _ entryID: String,
        key: KeyEquivalent,
        proxy: ScrollViewProxy
    ) -> KeyPress.Result {
        reorderSelectedEntry(entryID: entryID, offset: key == .upArrow ? -1 : 1, proxy: proxy)
        return .handled
    }

    private func reorderSelectedEntry(
        entryID: String? = nil,
        offset: Int,
        proxy: ScrollViewProxy
    ) {
        guard let entryID = entryID ?? trackInteraction.selectedTrackID else { return }
        let entries = resolvedEntries
        guard let source = entries.firstIndex(where: { $0.id.uuidString == entryID }),
              let destination = PlaylistInsertionPolicy.keyboardDestination(
                sourceIndex: source, itemCount: entries.count, offset: offset)
        else { return }
        moveEntry(entries[source].entry, toVisibleDestination: destination)
        if focusedOptionsEntryID == entryID {
            focusRequest &+= 1
        } else {
            focusedEntryID = entryID
            focusRequest &+= 1
        }
        proxy.scrollTo(entryID, anchor: .center)
    }

    private func heroHeader(proxy: ScrollViewProxy) -> some View {
        HStack(alignment: .center, spacing: 36) {
            VStack(alignment: .leading, spacing: 0) {
                CollectionDetailTitle(text: playlist.name, metrics: metrics, maxWidth: titleWidth)
                Spacer(minLength: 0)
                if resolvedTracks.isEmpty {
                    Text(CollectionDetailPresentation.emptyPlaylistSentence)
                        .font(ResonantFont.display(metrics.gutter == 56 ? 22 : 20, weight: .regular))
                        .foregroundColor(CollectionTrackRowLayout.secondaryColor.color)
                        .lineLimit(2)
                        .padding(.bottom, 12)
                } else if let metadata = CollectionDetailPresentation.playlistMetadata(
                    durations: resolvedTracks.map(\.duration)) {
                    Text(metadata)
                        .font(ResonantFont.display(metrics.gutter == 56 ? 24 : 20, weight: .regular))
                        .foregroundColor(CollectionTrackRowLayout.secondaryColor.color)
                        .lineLimit(1)
                        .padding(.bottom, 12)
                        .accessibilityIdentifier("playlist-metadata")
                }
                HStack(spacing: 16) {
                    if resolvedTracks.isEmpty {
                        ResonantHeroButton(title: "add songs", primary: true, height: metrics.actionHeight) {
                            persistFocus(.addSongs)
                            onAddTracks()
                        }
                            .focused($addTracksFocused)
                            .onChange(of: addTracksFocused) { _, focused in
                                if focused { proxy.scrollTo("playlist-header", anchor: .top) }
                            }
                            .accessibilityIdentifier("playlist-add-songs-button")
                    } else {
                        ResonantHeroButton(title: "play playlist", primary: true, height: metrics.actionHeight) {
                            engine.setQueue(
                                resolvedTracks, sourceEntryIDs: resolvedEntries.map(\.id))
                            engine.play()
                        }
                        .focused($playFocused)
                        .onChange(of: playFocused) { _, focused in
                            if focused { proxy.scrollTo("playlist-header", anchor: .top) }
                        }
                        .accessibilityIdentifier("playlist-play-button")
                        CollectionActionWord(
                            "add songs", height: metrics.actionHeight,
                            fontSize: metrics.actionHeight == 44 ? 21 : 19,
                            accessibilityID: "playlist-add-songs-button") {
                            persistFocus(.addSongs)
                            onAddTracks()
                        }
                            .focused($addTracksFocused)
                        CollectionActionWord(
                            "add to queue", height: metrics.actionHeight,
                            fontSize: metrics.actionHeight == 44 ? 21 : 19
                        ) {
                            engine.playLater(
                                resolvedTracks, sourceEntryIDs: resolvedEntries.map(\.id))
                        }
                        .focused($addQueueFocused)
                        .accessibilityIdentifier("playlist-add-queue-button")
                    }
                    CollectionEditPlaylistMenu(
                        height: metrics.actionHeight,
                        onRename: {
                            persistFocus(.editPlaylist)
                            onRename()
                        },
                        onDelete: {
                            persistFocus(.editPlaylist)
                            onDelete()
                        },
                        focusRequest: editFocusRequest,
                        onFocusChange: { editFocused = $0 }
                    )
                }
                .frame(height: metrics.actionHeight)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !coverEntries.isEmpty {
                CoverMosaic(entries: coverEntries)
                    .frame(width: metrics.artSize, height: metrics.artSize)
                    .accessibilityLabel("Playlist cover")
                    .accessibilityIdentifier("playlist-cover")
            }
        }
        .frame(height: metrics.headerHeight)
        .padding(.top, metrics.spaceBeforeHeader)
        .padding(.bottom, metrics.spaceAfterHeader)
        .accessibilityIdentifier("playlist-hero-header")
    }

    private func album(for track: Music) -> Album? {
        library.albums.first { $0.tracks.contains(where: { $0.id == track.id }) }
    }

    private func rowCover(for album: Album) -> CoverArt.Entry {
        if let usable = CollectionDetailPresentation.usableCover(for: album) { return usable }
        let entry = album.coverEntry
        return CoverArt.Entry(
            seed: entry.seed, palette: entry.palette, monogram: entry.monogram,
            catalogTag: nil, artworkData: nil)
    }

    private func moveEntry(_ entry: StoredPlaylistEntry, toVisibleDestination destination: Int) {
        let visibleEntries = resolvedEntries
        guard let storageDestination = PlaylistInsertionPolicy.storageDestination(
            visibleDestination: destination,
            visibleEntries: visibleEntries,
            orderedEntries: store.orderedEntries(for: playlist)) else { return }
        onMoveEntry(playlist, entry, storageDestination)
    }

    private func moveDraggedEntry(_ ids: [String], to index: Int, locationY: CGFloat) -> Bool {
        guard ids.count == 1, let id = ids.first else { return false }
        let entries = resolvedEntries
        guard let source = entries.firstIndex(where: { $0.id.uuidString == id }),
              entries.indices.contains(index) else { return false }
        let rowHeight = ResonantTrackRow.Variant.playlist.rowHeight(windowWidth: windowSize.width)
        let edge = PlaylistInsertionPolicy.edge(locationY: locationY, rowHeight: rowHeight)
        let destination = PlaylistInsertionPolicy.destination(
            sourceIndex: source, targetIndex: index, edge: edge)
        moveEntry(entries[source].entry, toVisibleDestination: destination)
        return true
    }

    private func insertionDelegate(for entryID: String, index: Int) -> PlaylistInsertionDropDelegate {
        let rowHeight = ResonantTrackRow.Variant.playlist.rowHeight(windowWidth: windowSize.width)
        return PlaylistInsertionDropDelegate(
            entryID: entryID,
            index: index,
            onEnter: { entryID, locationY in
                dragState.dropEntered(entryID: entryID, locationY: locationY, rowHeight: rowHeight)
            },
            onHover: { entryID, locationY in
                dragState.dropUpdated(entryID: entryID, locationY: locationY, rowHeight: rowHeight)
            },
            onExit: { dragState.dropExited(entryID: $0) },
            onDrop: { [self] id, targetIndex, locationY in
                let moved = moveDraggedEntry([id], to: targetIndex, locationY: locationY)
                dragState.performDrop()
                return moved
            }
        )
    }
}

private struct PlaylistInsertionDropDelegate: DropDelegate {
    let entryID: String
    let index: Int
    let onEnter: (String, CGFloat) -> Void
    let onHover: (String, CGFloat) -> Void
    let onExit: (String) -> Void
    let onDrop: (String, Int, CGFloat) -> Bool

    func dropEntered(info: DropInfo) { onEnter(entryID, info.location.y) }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        onHover(entryID, info.location.y)
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) { onExit(entryID) }

    func performDrop(info: DropInfo) -> Bool {
        onExit(entryID)
        guard let provider = info.itemProviders(for: [.text]).first else { return false }
        let locationY = info.location.y
        provider.loadObject(ofClass: NSString.self) { value, _ in
            guard let value = value as? NSString else { return }
            let id = String(value)
            DispatchQueue.main.async { _ = onDrop(id, index, locationY) }
        }
        return true
    }
}
