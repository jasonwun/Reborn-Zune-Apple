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

    static func destination(
        sourceIndex: Int,
        targetIndex: Int,
        edge: PlaylistInsertionEdge
    ) -> Int {
        let proposed = targetIndex + (edge == .bottom ? 1 : 0)
        return sourceIndex < proposed ? proposed - 1 : proposed
    }
}

enum PlaylistTabFocus: Equatable {
    case none
    case play
    case addTracks
    case entry(String)
}

public struct PlaylistScreen: View {
    let playlist: StoredPlaylist
    let library: ResonantLibrary
    let spacing: ResonantSpacing
    let engine: PlaybackEngine
    let focusRequestID: UInt
    let playlistActions: PlaylistActions?
    let onAddTracks: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void
    let onRemoveEntry: (StoredPlaylist, StoredPlaylistEntry) -> Void
    let onMoveEntry: (StoredPlaylist, StoredPlaylistEntry, Int) -> Void

    @State private var trackInteraction = ResonantTrackInteractionState()
    @State private var dragState = PlaylistDragState()
    @State private var headerBottom = CGFloat.greatestFiniteMagnitude
    @State private var headerHeight: CGFloat = 0
    @FocusState private var focusedEntryID: String?
    @FocusState private var playFocused: Bool
    @FocusState private var addTracksFocused: Bool
    @Environment(\.modelContext) private var modelContext
    @Environment(\.resonantLayout) private var layout
    @Environment(\.resonantWindowSize) private var windowSize

    public init(playlist: StoredPlaylist,
                library: ResonantLibrary,
                spacing: ResonantSpacing,
                engine: PlaybackEngine,
                focusRequestID: UInt = 0,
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
        self.focusRequestID = focusRequestID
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
        PlaylistArtwork.entries(tracks: resolvedTracks, albums: library.albums)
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

    private var tabFocus: PlaylistTabFocus {
        if playFocused { return .play }
        if addTracksFocused { return .addTracks }
        if let focusedEntryID { return .entry(focusedEntryID) }
        return .none
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if ResonantDetailLayout.isHeaderCollapsed(headerBottom: headerBottom) {
                compactHeader
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        heroHeader(proxy: proxy)
                            .id("playlist-header")
                            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { headerHeight = $0 }
                        if resolvedTracks.isEmpty {
                            emptyState
                                .padding(EdgeInsets(top: 32, leading: 4, bottom: 0, trailing: 4))
                        } else {
                            ForEach(Array(resolvedEntries.enumerated()), id: \.element.id) { index, resolved in
                                playlistRow(index: index, resolved: resolved, proxy: proxy)
                            }
                        }
                    }
                }
                .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y }) { _, offset in
                    guard headerHeight > 0 else { return }
                    headerBottom = headerHeight - offset
                }
                .background(PlaylistTabMonitor(focus: tabFocus) { backward in
                    moveTabFocus(backward: backward, proxy: proxy)
                })
            }
        }
        .onChange(of: focusRequestID) { _, _ in
            if resolvedTracks.isEmpty {
                addTracksFocused = true
            } else {
                playFocused = true
            }
        }
        .padding(.horizontal, spacing.padX)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .task(id: playlist.id) {
            headerBottom = .greatestFiniteMagnitude
            trackInteraction = ResonantTrackInteractionState()
        }
    }

    private func playlistRow(
        index: Int,
        resolved: PlaylistResolvedEntry,
        proxy: ScrollViewProxy
    ) -> some View {
        ResonantTrackRow(
            variant: .playlist,
            number: index + 1,
            track: resolved.track,
            coverEntry: library.albums.first(where: { $0.tracks.contains(where: { $0.id == resolved.track.id }) })?.coverEntry,
            playing: engine.currentItem?.id == resolved.track.id,
            selected: trackInteraction.selectedTrackID == resolved.id.uuidString,
            playlistActions: playlistActions,
            onPlay: {
                trackInteraction.handle(.returnKey, trackID: resolved.id.uuidString)
                engine.setQueue(resolvedTracks, startingAt: index)
                engine.play()
            },
            onSelect: { trackInteraction.handle(.singleClick, trackID: resolved.id.uuidString) },
            onPlayNext: { engine.playNext(resolved.track) },
            onPlayLater: { engine.playLater(resolved.track) },
            onRemove: { onRemoveEntry(playlist, resolved.entry) }
        )
        .accessibilityIdentifier("playlist-entry-\(resolved.id.uuidString)")
        .id(resolved.id.uuidString)
        .focused($focusedEntryID, equals: resolved.id.uuidString)
        .onKeyPress(keys: [.upArrow, .downArrow]) { press in
            moveEntryFocus(from: resolved.id.uuidString, press: press, proxy: proxy)
        }
        .padding(ResonantFocusTokens.layoutClearance)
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

    private func moveEntryFocus(
        from entryID: String,
        press: KeyPress,
        proxy: ScrollViewProxy
    ) -> KeyPress.Result {
        let ids = resolvedEntries.map { $0.id.uuidString }
        guard let index = ids.firstIndex(of: entryID) else { return .ignored }
        let offset = press.key == .upArrow ? -1 : 1
        let destination = min(max(0, index + offset), ids.count - 1)
        let id = ids[destination]
        focusedEntryID = id
        trackInteraction.handle(.singleClick, trackID: id)
        proxy.scrollTo(id, anchor: .center)
        return .handled
    }

    private func moveEntryTabFocus(
        from entryID: String,
        backward: Bool,
        proxy: ScrollViewProxy
    ) -> Bool {
        let ids = resolvedEntries.map { $0.id.uuidString }
        guard let index = ids.firstIndex(of: entryID) else { return false }
        if !backward && index == ids.count - 1 { return false }
        focusedEntryID = nil
        if backward {
            if index == 0 {
                addTracksFocused = true
                proxy.scrollTo("playlist-header", anchor: .top)
            } else {
                focusedEntryID = ids[index - 1]
                proxy.scrollTo(ids[index - 1], anchor: .center)
            }
        } else {
            focusedEntryID = ids[index + 1]
            proxy.scrollTo(ids[index + 1], anchor: .center)
        }
        return true
    }

    private func moveTabFocus(backward: Bool, proxy: ScrollViewProxy) -> Bool {
        switch tabFocus {
        case .none:
            return false
        case .play:
            guard !backward else { return false }
            playFocused = false
            addTracksFocused = true
            return true
        case .addTracks:
            addTracksFocused = false
            if backward {
                playFocused = true
                return true
            }
            guard let first = resolvedEntries.first else { return false }
            focusedEntryID = first.id.uuidString
            proxy.scrollTo(first.id.uuidString, anchor: .center)
            return true
        case .entry(let entryID):
            return moveEntryTabFocus(from: entryID, backward: backward, proxy: proxy)
        }
    }

    private func heroHeader(proxy: ScrollViewProxy) -> some View {
        HStack(alignment: .bottom, spacing: 48) {
            CoverMosaic(entries: coverEntries)
                .frame(width: 240, height: 240)
            VStack(alignment: .leading, spacing: 0) {
                ResonantText("PLAYLIST · \(resolvedTracks.count) TRACKS · \(totalRuntime)", style: .labelS, color: ResonantColors.ink2)
                    .padding(.bottom, 14)
                ResonantText(playlist.name, style: .detailTitle(for: windowSize))
                    .lineLimit(2)
                    .help(playlist.name)
                if !resolvedTracks.isEmpty {
                    ResonantText(artistSummary, style: .title1, color: ResonantColors.ink2)
                        .padding(.top, 8)
                }
                HStack(spacing: 12) {
                    ResonantButton("▶ play list", variant: .primary, size: .m, focused: $playFocused) {
                        guard !resolvedTracks.isEmpty else { return }
                        engine.setQueue(resolvedTracks)
                        engine.play()
                    }
                    .disabled(resolvedTracks.isEmpty)
                    .onChange(of: playFocused) { _, focused in
                        if focused { proxy.scrollTo("playlist-header", anchor: .top) }
                    }
                    .accessibilityIdentifier("playlist-play-button")
                    ResonantButton(
                        "+ add tracks", variant: .secondary, size: .m,
                        focused: $addTracksFocused, action: onAddTracks
                    )
                    .onChange(of: addTracksFocused) { _, focused in
                        if focused { proxy.scrollTo("playlist-header", anchor: .top) }
                    }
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
    }

    private var compactHeader: some View {
        HStack(spacing: 12) {
            CoverMosaic(entries: coverEntries)
                .frame(width: 36, height: 36)
            ResonantText(playlist.name, style: .title1)
                .lineLimit(1)
                .help(playlist.name)
            Spacer(minLength: 12)
            ResonantButton("Play", variant: .primary, size: .s) {
                engine.setQueue(resolvedTracks)
                engine.play()
            }
            .disabled(resolvedTracks.isEmpty)
        }
        .padding(.horizontal, ResonantFocusTokens.layoutClearance)
        .frame(height: ResonantDetailLayout.compactHeaderHeight)
        .background(ResonantColors.paper)
        .overlay(alignment: .bottom) {
            Rectangle().fill(ResonantColors.ink4).frame(height: 1)
        }
        .accessibilityIdentifier("playlist-compact-header")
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

    private func moveDraggedEntry(_ ids: [String], to index: Int, locationY: CGFloat) -> Bool {
        guard ids.count == 1, let id = ids.first else { return false }
        let entries = resolvedEntries
        guard let source = entries.firstIndex(where: { $0.id.uuidString == id }),
              entries.indices.contains(index) else { return false }
        let rowHeight = ResonantTrackRow.Variant.playlist.rowHeight(windowWidth: windowSize.width)
            + ResonantFocusTokens.layoutClearance * 2
        let edge = PlaylistInsertionPolicy.edge(locationY: locationY, rowHeight: rowHeight)
        let destination = PlaylistInsertionPolicy.destination(
            sourceIndex: source, targetIndex: index, edge: edge)
        onMoveEntry(playlist, entries[source].entry, destination)
        return true
    }

    private func insertionDelegate(for entryID: String, index: Int) -> PlaylistInsertionDropDelegate {
        let rowHeight = ResonantTrackRow.Variant.playlist.rowHeight(windowWidth: windowSize.width)
            + ResonantFocusTokens.layoutClearance * 2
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

private struct PlaylistInsertionDropDelegate: DropDelegate {
    let entryID: String
    let index: Int
    let onEnter: (String, CGFloat) -> Void
    let onHover: (String, CGFloat) -> Void
    let onExit: (String) -> Void
    let onDrop: (String, Int, CGFloat) -> Bool

    func dropEntered(info: DropInfo) {
        onEnter(entryID, info.location.y)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        update(info)
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) {
        onExit(entryID)
    }

    func performDrop(info: DropInfo) -> Bool {
        onExit(entryID)
        guard let provider = info.itemProviders(for: [.text]).first else { return false }
        let locationY = info.location.y
        provider.loadObject(ofClass: NSString.self) { value, _ in
            guard let value = value as? NSString else { return }
            let id = String(value)
            DispatchQueue.main.async {
                _ = onDrop(id, index, locationY)
            }
        }
        return true
    }

    private func update(_ info: DropInfo) {
        onHover(entryID, info.location.y)
    }
}

struct PlaylistTabMonitor: NSViewRepresentable {
    let focus: PlaylistTabFocus
    let onTab: (Bool) -> Bool

    final class Coordinator {
        var monitor: Any?
        weak var view: NSView?
        var focus = PlaylistTabFocus.none
        var onTab: ((Bool) -> Bool)?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.view = view
        context.coordinator.focus = focus
        context.coordinator.onTab = onTab
        installMonitor(context.coordinator)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.view = view
        context.coordinator.focus = focus
        context.coordinator.onTab = onTab
    }

    private func installMonitor(_ coordinator: Coordinator) {
        guard coordinator.monitor == nil else { return }
        coordinator.monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard coordinator.focus != .none,
                  let window = coordinator.view?.window, event.window == window,
                  event.keyCode == 48,
                  event.modifierFlags.intersection([.command, .option, .control]) == [] else { return event }
            let backward = event.modifierFlags.contains(.shift)
            let handled = MainActor.assumeIsolated { coordinator.onTab?(backward) ?? false }
            return handled ? nil : event
        }
    }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        if let monitor = coordinator.monitor { NSEvent.removeMonitor(monitor) }
        coordinator.monitor = nil
    }
}
