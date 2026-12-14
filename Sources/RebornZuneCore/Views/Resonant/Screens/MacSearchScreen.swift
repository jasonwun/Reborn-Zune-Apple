import AppKit
import SwiftUI

public enum MacSearchGridLayout {
    public static let minimumCardWidth = AlbumGridLayout.minimumCardWidth
    public static let maximumCardWidth = AlbumGridLayout.maximumCardWidth
    public static let columnGap = AlbumGridLayout.columnGap
    public static let rowGap = AlbumGridLayout.rowGap
    public static let horizontalContentPadding = AlbumGridLayout.focusClearance
    public static let cardColumns = AlbumGridLayout.cardColumns(
        minimum: minimumCardWidth,
        maximum: maximumCardWidth,
        spacing: columnGap
    )

    public static func gutter(windowWidth: CGFloat) -> CGFloat {
        ResonantWindowTokens.gutter(windowWidth: windowWidth)
    }

    public static func gridWidth(windowWidth: CGFloat) -> CGFloat {
        AlbumGridLayout.gridWidth(windowWidth: windowWidth)
    }

    public static func columnCount(windowWidth: CGFloat) -> Int {
        AlbumGridLayout.columnCount(windowWidth: windowWidth)
    }

    public static func columnCount(availableWidth: CGFloat) -> Int {
        AlbumGridLayout.columnCount(availableWidth: availableWidth)
    }
}

/// macOS Global Search. `SearchScreen` remains the fallback when no
/// `LibrarySearchClient` is supplied.
enum MacSearchFocusPolicy {
    static func focusesFieldOnAppear(
        searchFocusRequestID: UInt,
        handledSearchFocusRequestID: UInt
    ) -> Bool {
        searchFocusRequestID > handledSearchFocusRequestID
    }
}

enum MacSearchHeaderPolicy {
    static func showsHeader(mode: LibrarySearchMode, query: String) -> Bool {
        mode != .grouped
    }

    static func showsBackToResults(mode: LibrarySearchMode) -> Bool {
        mode != .grouped
    }

    static func topPadding(mode: LibrarySearchMode, windowWidth: CGFloat) -> CGFloat {
        guard mode == .grouped else { return 12 }
        return windowWidth < 1000 ? 16 : 24
    }
}

struct MacSearchScreen: View {
    let controller: LibrarySearchController
    let client: LibrarySearchClient
    let engine: PlaybackEngine
    let spacing: ResonantSpacing
    let router: ResonantRouter
    let playlistActions: PlaylistActions
    let libraryStatus: LibraryStatus?
    let isScanning: Bool
    let totalTrackCount: Int
    let onRetryLibrary: () -> Void
    let onOpenAlbum: (Album) -> Void
    let onOpenArtist: (Artist) -> Void
    let onPlayAlbum: (Album) -> Void

    private enum Focus: Hashable {
        case field
        case result(String)
    }

    @FocusState private var focus: Focus?
    @State private var artwork: [UUID: Data] = [:]
    @State private var keyMonitor: Any?
    @State private var keyHandler = MacSearchKeyHandler()
    @State private var scrollContext = MacSearchScrollContext()
    @State private var keyboardFocusVisible = false
    @State private var suppressRestoredFocusRing = false
    @Environment(\.resonantLayout) private var layout
    @Environment(\.resonantWindowSize) private var windowSize

    private var cardColumnCount: Int {
        MacSearchGridLayout.columnCount(windowWidth: windowSize.width)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if MacSearchHeaderPolicy.showsHeader(mode: controller.mode, query: controller.query) { header }
            searchField
            content
        }
        .padding(.top, MacSearchHeaderPolicy.topPadding(mode: controller.mode, windowWidth: windowSize.width))
        .padding(.horizontal, ResonantWindowTokens.gutter(windowWidth: windowSize.width))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .onAppear {
            let focusesSearchField = MacSearchFocusPolicy.focusesFieldOnAppear(
                searchFocusRequestID: router.searchFocusRequestID,
                handledSearchFocusRequestID: router.handledSearchFocusRequestID)
            if focusesSearchField { router.markSearchFocusRequestHandled() }
            suppressRestoredFocusRing = !focusesSearchField && controller.selectedResultID != nil
            focus = focusesSearchField ? .field : controller.selectedResultID.map(Focus.result) ?? .field
            if focusesSearchField {
                DispatchQueue.main.async { focus = .field }
            }
            keyHandler.move = { move($0, proxy: nil) }
            keyHandler.isFieldFocused = focus == .field
            if keyMonitor == nil {
                keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                    switch event.keyCode {
                    case 125:
                        DispatchQueue.main.async { keyHandler.move(.down) }
                    case 126 where controller.selectedResultID != nil:
                        DispatchQueue.main.async { keyHandler.move(.up) }
                    case 123 where controller.selectedResultID != nil && !keyHandler.isFieldFocused:
                        DispatchQueue.main.async { keyHandler.move(.left) }
                    case 124 where controller.selectedResultID != nil && !keyHandler.isFieldFocused:
                        DispatchQueue.main.async { keyHandler.move(.right) }
                    default:
                        return event
                    }
                    return nil
                }
            }
            Task { await controller.loadGenres() }
        }
        .onDisappear {
            if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
            keyMonitor = nil
        }
        .onChange(of: router.searchFocusRequestID) { _, requestID in
            guard MacSearchFocusPolicy.focusesFieldOnAppear(
                searchFocusRequestID: requestID,
                handledSearchFocusRequestID: router.handledSearchFocusRequestID) else { return }
            router.markSearchFocusRequestHandled()
            focus = .field
            DispatchQueue.main.async { focus = .field }
        }
        .onChange(of: focus) { _, newValue in
            keyHandler.isFieldFocused = newValue == .field
            if suppressRestoredFocusRing {
                keyboardFocusVisible = false
                suppressRestoredFocusRing = false
            } else {
                keyboardFocusVisible = newValue != nil && newValue != .field
            }
            if case .result(let id)? = newValue {
                DispatchQueue.main.async {
                    self.scrollContext.proxy?.scrollTo(id, anchor: .center)
                }
            }
        }
        .onChange(of: controller.results) { _, _ in
            keyHandler.move = { move($0, proxy: nil) }
        }
        .onChange(of: controller.mode) { _, _ in
            keyHandler.move = { move($0, proxy: nil) }
        }
        .onKeyPress(.escape) {
            controller.escape()
            focus = .field
            return .handled
        }
        .onKeyPress { _ in
            keyboardFocusVisible = focus != nil && focus != .field
            return .ignored
        }
        .simultaneousGesture(TapGesture().onEnded { keyboardFocusVisible = false })
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            ResonantText("SHOW ALL · \(modeTitle)", style: .labelS, color: ResonantColors.ink2)
            Spacer()
            if controller.showsLoadingIndicator {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel("Searching")
            }
            if MacSearchHeaderPolicy.showsBackToResults(mode: controller.mode) {
                ResonantButton("Back to Results", variant: .ghost, size: .s) {
                    controller.backToResults()
                    focus = .field
                }
                .padding(.horizontal, -(ResonantButtonStyle.focusRingOffset + ResonantButtonStyle.focusRingWidth))
            }
        }
        .padding(.bottom, 14)
    }

    private var searchField: some View {
        TextField("Search your library", text: Binding(
            get: { controller.query },
            set: { controller.updateQuery($0) }
        ))
        .textFieldStyle(.plain)
        .resonantText(.display3, text: controller.query)
        .focused($focus, equals: .field)
        .accessibilityIdentifier("global-search-field")
        .padding(.bottom, 14)
    }

    @ViewBuilder
    private var content: some View {
        if controller.phase == .failed {
            failureState(searchFailure: true)
        } else if totalTrackCount == 0, libraryStatus == .loading || isScanning {
            state(title: "Scanning your library…", subtitle: nil, retry: false)
        } else if totalTrackCount == 0, libraryStatus != nil {
            if case .failed = libraryStatus {
                failureState(searchFailure: false)
            } else {
                state(title: "Your library is empty",
                      subtitle: "Add a library source in Settings to start searching.", retry: false)
            }
        } else if totalTrackCount == 0 {
            state(title: "Your library is empty",
                  subtitle: "Add a library source in Settings to start searching.", retry: false)
        } else if LibrarySearchNormalizer.tokens(for: controller.query).isEmpty {
            emptyQuery
        } else if controller.results.isEmpty && controller.phase == .ready {
            state(title: "No Results", subtitle: "Try a different search term.", retry: false)
        } else {
            resultsView
        }
    }

    private var emptyQuery: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ResonantText("BROWSE BY GENRE", style: .labelS, color: ResonantColors.ink2)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 12)], spacing: 12) {
                    ForEach(controller.genres) { genre in
                        MacGenreTile(genre: genre) { router.go(.genre(genre.name)) }
                    }
                }
                .padding(.top, 16)
            }
            .padding(.horizontal, ResonantFocusTokens.layoutClearance)
            .padding(.bottom, 68 * layout.windowScale)
        }
        .padding(.horizontal, -ResonantFocusTokens.layoutClearance)
    }

    private var resultsView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 28) {
                    if controller.mode == .grouped {
                        songGroup(Array(controller.results.songs.prefix(10)))
                        artistGroup(Array(controller.results.artists.prefix(5)))
                        albumGroup(Array(controller.results.albums.prefix(5)))
                    } else {
                        switch controller.mode {
                        case .songs:
                            songGroup(controller.results.songs, showHeader: false)
                        case .artists:
                            artistGroup(controller.results.artists, showHeader: false)
                        case .albums:
                            albumGroup(controller.results.albums, showHeader: false)
                        case .grouped:
                            EmptyView()
                        }
                    }
                }
                .padding(.top, ResonantFocusTokens.layoutClearance)
                .padding(.horizontal, MacSearchGridLayout.horizontalContentPadding)
                .padding(.bottom, 68 * layout.windowScale)
            }
            .padding(.horizontal, -MacSearchGridLayout.horizontalContentPadding)
            .onAppear {
                scrollContext.proxy = proxy
                restoreScroll(proxy: proxy)
            }
            .onChange(of: controller.mode) { _, _ in
                scrollContext.proxy = proxy
                restoreScroll(proxy: proxy)
            }
            .onDisappear { scrollContext.proxy = nil }
        }
    }

    @ViewBuilder
    private func songGroup(_ songs: [TrackSnapshot], showHeader: Bool = true) -> some View {
        if !songs.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                if showHeader {
                    groupHeader(title: "Songs", count: controller.results.songs.count, mode: .songs)
                }
                ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                    let id = resultID(song: song)
                    ResonantTrackRow(
                        variant: .search,
                        track: music(song, artwork: artwork[song.id]),
                        selected: controller.selectedResultID == id,
                        playlistActions: playlistActions,
                        onPlay: { play(song: song) },
                        onSelect: { select(id: id, song: song) },
                        onPlayNext: { engine.playNext(music(song, artwork: artwork[song.id])) },
                        onPlayLater: { engine.playLater(music(song, artwork: artwork[song.id])) }
                    )
                    .accessibilityIdentifier("search-song-\(song.id.uuidString)")
                    .id(id)
                    .focusable()
                    .focused($focus, equals: .result(id))
                    .task(id: song.id) { await loadArtwork(song.id) }
                    if index < songs.count - 1 {
                        Divider().overlay(ResonantColors.ink4)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func artistGroup(_ artists: [LibrarySearchArtist], showHeader: Bool = true) -> some View {
        if !artists.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                if showHeader {
                    groupHeader(title: "Artists", count: controller.results.artists.count, mode: .artists)
                }
                LazyVGrid(columns: MacSearchGridLayout.cardColumns, spacing: MacSearchGridLayout.rowGap) {
                    ForEach(artists) { artist in
                        let id = resultID(artist: artist)
                        SearchArtistCard(
                            artist: artist,
                            isSelected: controller.selectedResultID == id,
                            isFocusVisible: keyboardFocusVisible && focus == .result(id),
                            onOpen: { open(artist: artist) })
                        .id(id)
                        .focusable()
                        .focused($focus, equals: .result(id))
                        .focusEffectDisabled()
                        .onKeyPress(.return) {
                            open(artist: artist)
                            return .handled
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func albumGroup(_ albums: [LibrarySearchAlbum], showHeader: Bool = true) -> some View {
        if !albums.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                if showHeader {
                    groupHeader(title: "Albums", count: controller.results.albums.count, mode: .albums)
                }
                LazyVGrid(columns: MacSearchGridLayout.cardColumns, spacing: MacSearchGridLayout.rowGap) {
                    ForEach(albums) { album in
                        let id = resultID(album: album)
                        SearchAlbumCard(
                            album: album,
                            artwork: album.artworkTrackID.flatMap { artwork[$0] },
                            isSelected: controller.selectedResultID == id,
                            isFocusVisible: keyboardFocusVisible && focus == .result(id),
                            onPlay: { play(album: album) },
                            onOpen: { open(album: album) }
                        )
                        .id(id)
                        .focusable()
                        .focused($focus, equals: .result(id))
                        .focusEffectDisabled()
                        .onKeyPress(.return) {
                            open(album: album)
                            return .handled
                        }
                        .task(id: album.artworkTrackID) {
                            if let id = album.artworkTrackID { await loadArtwork(id) }
                        }
                    }
                }
            }
        }
    }

    private func groupHeader(title: String, count: Int, mode: LibrarySearchMode) -> some View {
        HStack {
            ResonantText("\(title) · \(count)", style: .labelM, color: ResonantColors.ink2)
            Spacer()
            ResonantButton("Show All", variant: .ghost, size: .s) { controller.showAll(mode) }
                .padding(.horizontal, -(ResonantButtonStyle.focusRingOffset + ResonantButtonStyle.focusRingWidth))
        }
        .padding(.bottom, 10)
    }

    private func state(title: String, subtitle: String?, retry: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ResonantText(title, style: .display4)
            if let subtitle {
                ResonantText(subtitle, style: .bodyL, color: ResonantColors.ink2)
            }
            if retry {
                ResonantButton("Retry", variant: .secondary, size: .s) { Task { await controller.retry() } }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func failureState(searchFailure: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ResonantText("Search unavailable. Try again.", style: .display4)
            ResonantButton("Retry", variant: .secondary, size: .s) {
                if searchFailure { Task { await controller.retry() } }
                else { onRetryLibrary() }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var modeTitle: String {
        switch controller.mode {
        case .grouped: return "RESULTS"
        case .songs: return "SONGS · \(controller.results.songs.count)"
        case .artists: return "ARTISTS · \(controller.results.artists.count)"
        case .albums: return "ALBUMS · \(controller.results.albums.count)"
        }
    }

    private var navigationItems: [LibrarySearchNavigationItem] {
        switch controller.mode {
        case .grouped:
            return controller.results.songs.prefix(10).enumerated().map {
                LibrarySearchNavigationItem(id: resultID(song: $0.element), group: .songs,
                                            index: $0.offset, columns: 1)
            } + controller.results.artists.prefix(5).enumerated().map {
                LibrarySearchNavigationItem(id: resultID(artist: $0.element), group: .artists,
                                            index: $0.offset, columns: cardColumnCount)
            } + controller.results.albums.prefix(5).enumerated().map {
                LibrarySearchNavigationItem(id: resultID(album: $0.element), group: .albums,
                                            index: $0.offset, columns: cardColumnCount)
            }
        case .songs:
            return controller.results.songs.enumerated().map {
                LibrarySearchNavigationItem(id: resultID(song: $0.element), group: .songs,
                                            index: $0.offset, columns: 1)
            }
        case .artists:
            return controller.results.artists.enumerated().map {
                LibrarySearchNavigationItem(id: resultID(artist: $0.element), group: .artists,
                                            index: $0.offset, columns: cardColumnCount)
            }
        case .albums:
            return controller.results.albums.enumerated().map {
                LibrarySearchNavigationItem(id: resultID(album: $0.element), group: .albums,
                                            index: $0.offset, columns: cardColumnCount)
            }
        }
    }

    private func move(_ direction: LibrarySearchDirection, proxy: ScrollViewProxy?) {
        let destination = LibrarySearchNavigation.move(
            from: controller.selectedResultID, direction: direction, in: navigationItems)
        guard let destination else {
            controller.clearSelection()
            focus = .field
            return
        }
        select(id: destination)
        focus = .result(destination)
        keyboardFocusVisible = true
        keyHandler.isFieldFocused = false
        let visibleProxy = proxy ?? scrollContext.proxy
        visibleProxy?.scrollTo(destination, anchor: .center)
    }

    private func restoreScroll(proxy: ScrollViewProxy) {
        guard let id = controller.scrollAnchorID else { return }
        DispatchQueue.main.async { proxy.scrollTo(id, anchor: .center) }
    }

    private func select(id: String) {
        if id.hasPrefix("song:"), let song = controller.results.songs.first(where: { resultID(song: $0) == id }) {
            controller.select(songID: song.id)
        } else if id.hasPrefix("artist:"), let artist = controller.results.artists.first(where: { resultID(artist: $0) == id }) {
            controller.select(artistID: artist.id)
        } else if id.hasPrefix("album:"), let album = controller.results.albums.first(where: { resultID(album: $0) == id }) {
            controller.select(albumID: album.id)
        }
    }

    private func select(id: String, song: TrackSnapshot) {
        controller.select(songID: song.id)
        keyboardFocusVisible = false
        keyHandler.isFieldFocused = false
    }

    private func play(song: TrackSnapshot) {
        controller.select(songID: song.id)
        let snapshot = controller.results.songs
        guard let index = snapshot.firstIndex(where: { $0.id == song.id }) else { return }
        Task {
            let tracks = await client.music(snapshot)
            guard tracks.count == snapshot.count else { return }
            engine.setQueue(tracks, startingAt: index)
            engine.play()
        }
    }

    private func open(artist result: LibrarySearchArtist) {
        controller.select(artistID: result.id)
        onOpenArtist(Artist(id: result.id, name: result.name, albums: []))
    }

    private func open(album result: LibrarySearchAlbum) {
        controller.select(albumID: result.id)
        onOpenAlbum(Album(id: result.id, title: result.title, albumArtist: result.albumArtist,
                          year: result.year, tracks: []))
    }

    private func play(album result: LibrarySearchAlbum) {
        controller.select(albumID: result.id)
        onPlayAlbum(Album(id: result.id, title: result.title, albumArtist: result.albumArtist,
                          year: result.year, tracks: []))
    }

    private func music(_ song: TrackSnapshot, artwork: Data?) -> Music {
        Music(id: song.id.uuidString, url: URL(fileURLWithPath: song.path), title: song.title,
              artist: song.artist, albumArtist: song.albumArtist, albumTitle: song.albumTitle,
              year: song.year, trackNumber: song.trackNumber, discNumber: song.discNumber,
              genre: song.genre, duration: song.duration, artworkData: artwork)
    }

    private func loadArtwork(_ id: UUID) async {
        guard artwork[id] == nil else { return }
        let loaded = await client.artwork([id])
        if let data = loaded[id] { artwork[id] = data }
    }

    private func resultID(song: TrackSnapshot) -> String { "song:\(song.id.uuidString)" }
    private func resultID(artist: LibrarySearchArtist) -> String { "artist:\(artist.id)" }
    private func resultID(album: LibrarySearchAlbum) -> String { "album:\(album.id)" }
}

private struct SearchArtistCard: View {
    let artist: LibrarySearchArtist
    let isSelected: Bool
    let isFocusVisible: Bool
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 12) {
                ArtistMonogram(entry: ArtistMonogram.Entry(
                    seed: artist.id, palette: [ResonantColors.ink, ResonantColors.surfaceElevated, ResonantColors.accent],
                    monogram: String(artist.name.prefix(2)), catalogTag: nil))
                    .frame(maxWidth: .infinity)
                    .aspectRatio(1, contentMode: .fit)
                    .resonantFocusRing(visible: isFocusVisible)
                ResonantText(artist.name, style: .title1)
                    .lineLimit(2)
                    .help(artist.name)
                ResonantText([artist.genre, "\(artist.albumCount) \(artist.albumCount == 1 ? "ALBUM" : "ALBUMS")"]
                    .compactMap { $0 }.joined(separator: " · "),
                    style: .labelS,
                    color: ResonantColors.ink2)
            }
            .background(isSelected ? ResonantColors.ink4.opacity(0.45) : .clear)
        }
        .buttonStyle(.plain)
    }
}

struct SearchAlbumCard: View {
    let album: LibrarySearchAlbum
    let artwork: Data?
    let isSelected: Bool
    let isFocusVisible: Bool
    let onPlay: () -> Void
    let onOpen: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 10) {
                ZStack(alignment: .bottomTrailing) {
                    SearchArtwork(data: artwork, seed: album.id, monogram: String(album.title.prefix(2)))
                    if hovering {
                        ResonantPlayDisc(title: "Play \(album.title)", action: onPlay)
                            .padding(12)
                    }
                }
                .resonantFocusRing(visible: isFocusVisible)
                ResonantText(album.title, style: .title1)
                    .lineLimit(2)
                    .help(album.title)
                ResonantText([album.albumArtist, album.year.map(String.init), album.genre]
                    .compactMap { $0 }.joined(separator: " · "),
                    style: .labelS,
                    color: ResonantColors.ink2)
                    .lineLimit(1)
            }
            .background(isSelected ? ResonantColors.ink4.opacity(0.45) : .clear)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

struct SearchArtwork: View {
    let data: Data?
    let seed: String
    let monogram: String

    var body: some View {
        if let data, let image = NSImage(data: data) {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
                .aspectRatio(1, contentMode: .fit)
                .clipped()
        } else {
            CoverArt(entry: CoverArt.Entry(
                seed: seed, palette: [ResonantColors.ink, ResonantColors.surfaceElevated, ResonantColors.accent],
                monogram: monogram, catalogTag: nil))
        }
    }
}

private final class MacSearchScrollContext {
    var proxy: ScrollViewProxy?
}

private final class MacSearchKeyHandler {
    var move: (LibrarySearchDirection) -> Void = { _ in }
    var isFieldFocused = false
}

private struct MacGenreTile: View {
    let genre: LibrarySearchGenre
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 8) {
                Spacer()
                ResonantText(genre.name, style: .display5, color: ResonantColors.OnArt.v100)
                    .lineLimit(2)
                ResonantText("GENRE · \(genre.count) \(genre.count == 1 ? "TRACK" : "TRACKS")", style: .labelS, color: ResonantColors.OnArt.v72)
            }
            .foregroundColor(ResonantColors.OnArt.v100)
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 130, alignment: .leading)
            .background(Color(rgb: 0x15140F))
        }
        .buttonStyle(.plain)
        .resonantFocusable()
        .onKeyPress(.return) {
            onTap()
            return .handled
        }
    }
}
