import AppKit
import CoreImage
import SwiftUI

public enum MacSearchPresentation {
    public static let clearHint = "ESC CLEAR"

    public static func resultCount(_ results: LibrarySearchResults) -> Int {
        results.songs.count + results.albums.count + results.artists.count
    }

    public static func resultCountTitle(_ results: LibrarySearchResults) -> String {
        "\(resultCount(results)) RESULTS"
    }

    public static func filterTitle(for mode: LibrarySearchMode, results: LibrarySearchResults) -> String {
        switch mode {
        case .grouped: "All"
        case .songs: "Songs · \(results.songs.count)"
        case .albums: "Albums · \(results.albums.count)"
        case .artists: "Artists · \(results.artists.count)"
        }
    }
}

public enum MacSearchResultsLayout {
    public static let columnGap: CGFloat = 48
    public static let overviewAlbumColumnCount = 3
    public static let overviewSongLimit = 5
    public static let compactArtistCoverSize: CGFloat = 44
    public static let overviewArtistGap: CGFloat = 24
    public static let keyboardGroupOrder: [LibrarySearchMode] = [.songs, .albums, .artists]

    public static func columnCount(windowWidth: CGFloat) -> Int {
        windowWidth >= 1280 ? 2 : 1
    }

    public static func columnWidths(windowWidth: CGFloat) -> [CGFloat] {
        let count = columnCount(windowWidth: windowWidth)
        let availableWidth = MacSearchGridLayout.gridWidth(windowWidth: windowWidth)
        let width = (availableWidth - CGFloat(count - 1) * columnGap) / CGFloat(count)
        return Array(repeating: width, count: count)
    }
}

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
    static let emptyGenreTopSpacing: CGFloat = 28

    static func topPadding(mode: LibrarySearchMode, windowWidth: CGFloat) -> CGFloat {
        windowWidth < 1000 ? 16 : 24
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

    private var queryFieldActive: Bool {
        focus == .field
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            searchField
            if !LibrarySearchNormalizer.tokens(for: controller.query).isEmpty {
                FilterChipRow(
                    label: "",
                    value: controller.mode,
                    options: [LibrarySearchMode.grouped, .songs, .albums, .artists].map {
                        ($0, MacSearchPresentation.filterTitle(for: $0, results: controller.results))
                    },
                    onChange: { mode in
                        if mode == .grouped { controller.backToResults() }
                        else { controller.showAll(mode) }
                    }
                )
                .padding(.top, 10)
                .accessibilityIdentifier("search-filter-row")
            }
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
                    case 36 where controller.selectedSongID != nil:
                        if event.modifierFlags.contains(.command) {
                            DispatchQueue.main.async { openSelectedSongAlbum() }
                        } else {
                            DispatchQueue.main.async { playSelectedSong() }
                        }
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

    private var searchField: some View {
        HStack(spacing: 16) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: windowSize.width < 1000 ? 24 : 30, weight: .light))
                .foregroundColor(queryFieldActive ? ResonantColors.ink2 : ResonantColors.ink3)
                .accessibilityHidden(true)
            MacSearchNativeTextField(
                text: Binding(
                    get: { controller.query },
                    set: { controller.updateQuery($0) }
                ),
                placeholder: "songs, albums, artists",
                isActive: focus == .field,
                onFocusChange: { active in
                    if active { focus = .field }
                    else if focus == .field { focus = nil }
                }
            )
            .frame(maxWidth: .infinity, minHeight: 86, maxHeight: 86, alignment: .leading)
            .focusable()
            .focused($focus, equals: .field)
            .focusEffectDisabled()
            if controller.query.isEmpty {
                ResonantKeycap("⌘F")
            } else {
                if controller.showsLoadingIndicator {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Searching")
                        .accessibilityIdentifier("search-loading-indicator")
                }
                ResonantText(MacSearchPresentation.resultCountTitle(controller.results), style: .labelS, color: ResonantColors.ink2)
                    .fixedSize()
                    .accessibilityIdentifier("search-result-count")
                Button {
                    controller.clearQuery()
                    focus = .field
                } label: {
                    ResonantKeycap(MacSearchPresentation.clearHint)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear Search")
                .accessibilityIdentifier("search-clear-button")
                .resonantFocusable()
                .resonantKeyboardActivation {
                    controller.clearQuery()
                    focus = .field
                }
            }
        }
        .padding(.bottom, 10)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(queryFieldActive ? ResonantColors.accent : ResonantColors.ink4)
                .frame(height: MacSearchSelectionPolicy.queryUnderlineHeight(
                    isFieldFocused: focus == .field,
                    selectedSongID: controller.selectedSongID
                ))
        }
        .padding(.bottom, 4)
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
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220, maximum: 320), spacing: 12)], spacing: 12) {
                    ForEach(controller.genres) { genre in
                        MacGenreTile(
                            genre: genre,
                            artwork: genre.artworkTrackID.flatMap { artwork[$0] }
                        ) { router.go(.genre(genre.name)) }
                        .task(id: genre.artworkTrackID) {
                            if let id = genre.artworkTrackID { await loadArtwork(id) }
                        }
                    }
                }
                .padding(.top, 16)
            }
            .padding(.horizontal, ResonantFocusTokens.layoutClearance)
            .padding(.bottom, 68 * layout.windowScale)
        }
        .padding(.horizontal, -ResonantFocusTokens.layoutClearance)
        .padding(.top, MacSearchHeaderPolicy.emptyGenreTopSpacing)
    }

    private var resultsView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                Group {
                    if controller.mode == .grouped {
                        if MacSearchResultsLayout.columnCount(windowWidth: windowSize.width) == 2 {
                            HStack(alignment: .top, spacing: MacSearchResultsLayout.columnGap) {
                                let widths = MacSearchResultsLayout.columnWidths(windowWidth: windowSize.width)
                                VStack(alignment: .leading, spacing: 36) {
                                    albumGroup(Array(controller.results.albums.prefix(3)), overview: true)
                                    artistGroup(Array(controller.results.artists.prefix(2)), overview: true)
                                }
                                .frame(width: widths[0], alignment: .topLeading)
                                songGroup(Array(controller.results.songs.prefix(MacSearchResultsLayout.overviewSongLimit)), showKeyboardHint: true)
                                    .frame(width: widths[1], alignment: .topLeading)
                            }
                        } else {
                            LazyVStack(alignment: .leading, spacing: 28) {
                                songGroup(Array(controller.results.songs.prefix(10)))
                                albumGroup(Array(controller.results.albums.prefix(5)))
                                artistGroup(Array(controller.results.artists.prefix(5)))
                            }
                        }
                    } else {
                        LazyVStack(alignment: .leading, spacing: 28) {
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
                }
                .padding(.top, 24)
                .padding(.horizontal, MacSearchGridLayout.horizontalContentPadding)
                .padding(.bottom, 24)
            }
            .padding(.horizontal, -MacSearchGridLayout.horizontalContentPadding)
            .id(controller.mode)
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
    private func songGroup(_ songs: [TrackSnapshot], showHeader: Bool = true, showKeyboardHint: Bool = false) -> some View {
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
                if showKeyboardHint {
                    ResonantText("↑ ↓ MOVE · ↵ PLAY · ⌘↵ OPEN ALBUM", style: .labelS, color: ResonantColors.ink3)
                        .padding(.top, 14)
                        .accessibilityIdentifier("search-song-keyboard-hint")
                }
            }
        }
    }

    @ViewBuilder
    private func artistGroup(_ artists: [LibrarySearchArtist], showHeader: Bool = true, overview: Bool = false) -> some View {
        if !artists.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                if showHeader {
                    groupHeader(title: "Artists", count: controller.results.artists.count, mode: .artists)
                }
                if overview {
                    HStack(spacing: MacSearchResultsLayout.overviewArtistGap) {
                        artistRows(artists, overview: true)
                    }
                } else {
                    LazyVGrid(columns: MacSearchGridLayout.cardColumns, spacing: MacSearchGridLayout.rowGap) {
                        artistRows(artists, overview: false)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func artistRows(_ artists: [LibrarySearchArtist], overview: Bool) -> some View {
        ForEach(artists) { artist in
            let id = resultID(artist: artist)
            Group {
                if overview {
                    SearchArtistCompactRow(
                        artist: artist,
                        isSelected: controller.selectedResultID == id,
                        isFocusVisible: keyboardFocusVisible && focus == .result(id),
                        onOpen: { open(artist: artist) }
                    )
                } else {
                    SearchArtistCard(
                        artist: artist,
                        isSelected: controller.selectedResultID == id,
                        isFocusVisible: keyboardFocusVisible && focus == .result(id),
                        onOpen: { open(artist: artist) })
                }
            }
            .id(id)
            .focusable()
            .focused($focus, equals: .result(id))
            .focusEffectDisabled()
            .resonantKeyboardActivation { open(artist: artist) }
        }
    }

    @ViewBuilder
    private func albumGroup(_ albums: [LibrarySearchAlbum], showHeader: Bool = true, overview: Bool = false) -> some View {
        if !albums.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                if showHeader {
                    groupHeader(title: "Albums", count: controller.results.albums.count, mode: .albums)
                }
                LazyVGrid(
                    columns: overview
                        ? Array(repeating: GridItem(.flexible(), spacing: 24, alignment: .top), count: MacSearchResultsLayout.overviewAlbumColumnCount)
                        : MacSearchGridLayout.cardColumns,
                    spacing: overview ? 28 : MacSearchGridLayout.rowGap
                ) {
                    ForEach(albums) { album in
                        let id = resultID(album: album)
                        SearchAlbumCard(
                            album: album,
                            artwork: album.artworkTrackID.flatMap { artwork[$0] },
                            titleStyle: overview ? .title2 : .title1,
                            compactMetadata: overview,
                            isSelected: controller.selectedResultID == id,
                            isFocusVisible: keyboardFocusVisible && focus == .result(id),
                            onPlay: { play(album: album) },
                            onOpen: { open(album: album) }
                        )
                        .id(id)
                        .focusable()
                        .focused($focus, equals: .result(id))
                        .focusEffectDisabled()
                        .resonantKeyboardActivation { open(album: album) }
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
            ResonantButton("Show all \(count)", variant: .ghost, size: .s) { controller.showAll(mode) }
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

    private var navigationItems: [LibrarySearchNavigationItem] {
        switch controller.mode {
        case .grouped:
            let overviewCardColumns = MacSearchResultsLayout.columnCount(windowWidth: windowSize.width) == 2
                ? MacSearchResultsLayout.overviewAlbumColumnCount : cardColumnCount
            let songLimit = MacSearchResultsLayout.columnCount(windowWidth: windowSize.width) == 2
                ? MacSearchResultsLayout.overviewSongLimit : 10
            return MacSearchResultsLayout.keyboardGroupOrder.flatMap { mode in
                switch mode {
                case .songs:
                    return controller.results.songs.prefix(songLimit).enumerated().map {
                        LibrarySearchNavigationItem(id: resultID(song: $0.element), group: .songs,
                                                    index: $0.offset, columns: 1)
                    }
                case .artists:
                    return controller.results.artists.prefix(5).enumerated().map {
                        LibrarySearchNavigationItem(id: resultID(artist: $0.element), group: .artists,
                                                    index: $0.offset, columns: overviewCardColumns)
                    }
                case .albums:
                    return controller.results.albums.prefix(5).enumerated().map {
                        LibrarySearchNavigationItem(id: resultID(album: $0.element), group: .albums,
                                                    index: $0.offset, columns: overviewCardColumns)
                    }
                case .grouped:
                    return []
                }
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
        let keepsQueryFocus = focus == .field && destination.hasPrefix("song:")
        select(id: destination)
        focus = keepsQueryFocus ? .field : .result(destination)
        keyboardFocusVisible = !keepsQueryFocus
        keyHandler.isFieldFocused = keepsQueryFocus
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

    private func playSelectedSong() {
        guard let selectedSongID = controller.selectedSongID,
              let song = controller.results.songs.first(where: { $0.id == selectedSongID })
        else { return }
        play(song: song)
    }

    private func openSelectedSongAlbum() {
        guard let selectedSongID = controller.selectedSongID,
              let song = controller.results.songs.first(where: { $0.id == selectedSongID })
        else { return }
        let title = song.albumTitle ?? "Unknown Album"
        let artist = song.albumArtist ?? song.artist ?? "Unknown Artist"
        if let result = controller.results.albums.first(where: {
            $0.title == title && $0.albumArtist == artist
        }) {
            open(album: result)
            return
        }
        onOpenAlbum(Album(
            id: Album.makeID(title: title, albumArtist: artist),
            title: title,
            albumArtist: artist,
            year: song.year,
            tracks: []
        ))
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

private struct SearchArtistCompactRow: View {
    let artist: LibrarySearchArtist
    let isSelected: Bool
    let isFocusVisible: Bool
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                ArtistInitialsAvatar(
                    name: artist.name,
                    size: MacSearchResultsLayout.compactArtistCoverSize
                )
                .resonantFocusRing(visible: isFocusVisible)
                ResonantText(artist.name, style: .title2)
                    .lineLimit(1)
                    .help(artist.name)
            }
            .background(isSelected ? ResonantColors.surfaceElevated : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct SearchAlbumCard: View {
    let album: LibrarySearchAlbum
    let artwork: Data?
    let titleStyle: ResonantTextStyle
    let compactMetadata: Bool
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
                ResonantText(album.title, style: titleStyle)
                    .lineLimit(compactMetadata ? 1 : 2)
                    .help(album.title)
                ResonantText(compactMetadata
                    ? "ALBUM · \(album.albumArtist)"
                    : [album.albumArtist, album.year.map(String.init), album.genre]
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

enum MacSearchSelectionPolicy {
    static func queryFieldIsActive(isFieldFocused: Bool, selectedSongID _: UUID?) -> Bool {
        isFieldFocused
    }

    static func queryUnderlineHeight(isFieldFocused: Bool, selectedSongID: UUID?) -> CGFloat {
        queryFieldIsActive(isFieldFocused: isFieldFocused, selectedSongID: selectedSongID) ? 2 : 1
    }

    static func shouldCollapseAutomaticSelection(from previousActive: Bool, to active: Bool) -> Bool {
        !previousActive && active
    }

    static var selectionBackgroundColor: NSColor {
        ResonantColorTokens.accent.nsColor.blended(
            withFraction: 0.28,
            of: ResonantColorTokens.paper.nsColor
        ) ?? ResonantColorTokens.surfaceHover.nsColor
    }
}

final class ResonantSearchTextView: NSTextView {
    var placeholder = ""

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if selectedRange.length > 0, let textContainer, let layoutManager {
            let glyphRange = layoutManager.glyphRange(
                forCharacterRange: selectedRange,
                actualCharacterRange: nil
            )
            ResonantColorTokens.accent.nsColor.withAlphaComponent(0.28).setFill()
            layoutManager.enumerateEnclosingRects(
                forGlyphRange: glyphRange,
                withinSelectedGlyphRange: glyphRange,
                in: textContainer
            ) { rect, _ in
                rect.fill()
            }
        }
        guard string.isEmpty, !placeholder.isEmpty else { return }
        placeholder.draw(in: bounds, withAttributes: [
            .font: ResonantTextStyle.display3.appKitFont(
                size: ResonantTextStyle.display3.size,
                text: placeholder
            ),
            .foregroundColor: ResonantColorTokens.ink3.nsColor,
            .kern: ResonantTextStyle.display3.trackingPoints(for: placeholder),
        ])
    }

    override var selectedTextAttributes: [NSAttributedString.Key: Any] {
        get {
            [
                .backgroundColor: MacSearchSelectionPolicy.selectionBackgroundColor,
                .foregroundColor: ResonantColorTokens.ink.nsColor,
            ]
        }
        set {
            super.selectedTextAttributes = newValue
        }
    }
}

struct MacSearchNativeTextField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let isActive: Bool
    let onFocusChange: (Bool) -> Void

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
        var wasActive = false
        var text: Binding<String>?
        var onFocusChange: ((Bool) -> Void)?

        func textDidBeginEditing(_ notification: Notification) {
            onFocusChange?(true)
        }

        func textDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextView else { return }
            text?.wrappedValue = field.string
        }

        func style(_ editor: NSTextView, text: String) {
            editor.insertionPointColor = ResonantColorTokens.accent.nsColor
            editor.typingAttributes[.font] = ResonantTextStyle.display3.appKitFont(
                size: ResonantTextStyle.display3.size,
                text: text
            )
            editor.typingAttributes[.kern] = ResonantTextStyle.display3.trackingPoints(for: text)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    static func synchronizeFirstResponder(
        of textView: NSTextView,
        text: String,
        isActive: Bool,
        wasActive: Bool,
        shouldCollapseSelection: Bool
    ) {
        if isActive {
            if textView.window?.firstResponder !== textView {
                textView.window?.makeFirstResponder(textView)
            }
            if shouldCollapseSelection {
                textView.selectedRange = NSRange(location: text.utf16.count, length: 0)
            }
        } else if wasActive, textView.window?.firstResponder === textView {
            textView.window?.makeFirstResponder(nil)
        }
    }

    func makeNSView(context: Context) -> ResonantSearchTextView {
        let field = ResonantSearchTextView()
        field.delegate = context.coordinator
        field.drawsBackground = false
        field.focusRingType = .none
        field.textColor = ResonantColorTokens.ink.nsColor
        field.isRichText = false
        field.isFieldEditor = true
        field.textContainer?.maximumNumberOfLines = 1
        field.textContainer?.lineBreakMode = .byClipping
        field.textContainer?.widthTracksTextView = true
        field.textContainerInset = .zero
        field.isAutomaticSpellingCorrectionEnabled = false
        field.isAutomaticDashSubstitutionEnabled = false
        field.isAutomaticQuoteSubstitutionEnabled = false
        field.setAccessibilityIdentifier("global-search-field")
        context.coordinator.text = $text
        context.coordinator.onFocusChange = onFocusChange
        return field
    }

    func updateNSView(_ nsView: ResonantSearchTextView, context: Context) {
        if nsView.string != text {
            nsView.string = text
        }
        nsView.font = ResonantTextStyle.display3.appKitFont(
            size: ResonantTextStyle.display3.size,
            text: text
        )
        nsView.placeholder = placeholder
        nsView.needsDisplay = true
        let wasActive = context.coordinator.wasActive
        let shouldCollapse = MacSearchSelectionPolicy.shouldCollapseAutomaticSelection(
            from: wasActive,
            to: isActive
        )
        context.coordinator.wasActive = isActive
        DispatchQueue.main.async {
            if isActive { context.coordinator.style(nsView, text: text) }
            Self.synchronizeFirstResponder(
                of: nsView,
                text: text,
                isActive: isActive,
                wasActive: wasActive,
                shouldCollapseSelection: shouldCollapse
            )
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

public enum GenreTilePresentation {
    public static let stripeWidth: CGFloat = 3
    public static let coverSize: CGFloat = 64

    public static func title(_ genre: LibrarySearchGenre) -> String {
        genre.name.lowercased()
    }

    public static func background(hovering: Bool) -> ResonantColorValue {
        hovering ? .surfaceHover : .surfaceElevated
    }

    public static func countTitle(_ genre: LibrarySearchGenre) -> String {
        let tracks = genre.count == 1 ? "TRACK" : "TRACKS"
        let albums = genre.albumCount == 1 ? "ALBUM" : "ALBUMS"
        return "\(genre.count) \(tracks) · \(genre.albumCount) \(albums)"
    }

    public static func stripeColor(genre: LibrarySearchGenre, artwork: Data?) -> Color {
        guard let artwork,
              let image = NSImage(data: artwork),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let filter = CIFilter(name: "CIAreaAverage", parameters: [
                kCIInputImageKey: CIImage(cgImage: cgImage),
                kCIInputExtentKey: CIVector(cgRect: CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height)),
              ]),
              let output = filter.outputImage
        else {
            return ResonantSynth.palette(for: genre.name).first ?? ResonantColors.ink2
        }
        var pixel: [UInt8] = [0, 0, 0, 255]
        CIContext().render(
            output,
            toBitmap: &pixel,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        return Color(
            red: Double(pixel[0]) / 255,
            green: Double(pixel[1]) / 255,
            blue: Double(pixel[2]) / 255
        )
    }
}

private struct MacGenreTile: View {
    let genre: LibrarySearchGenre
    let artwork: Data?
    let onTap: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: onTap) {
            ZStack(alignment: .topTrailing) {
                GenreTilePresentation.background(hovering: hovering).color
                CoverArt(
                    seed: genre.artworkTrackID?.uuidString ?? genre.name,
                    palette: ResonantSynth.palette(for: genre.name),
                    monogram: String(genre.name.prefix(2)),
                    artworkData: artwork,
                    castsShadow: false
                )
                .frame(width: GenreTilePresentation.coverSize, height: GenreTilePresentation.coverSize)
                .rotationEffect(.degrees(8))
                .offset(x: 8, y: -8)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    Spacer(minLength: 24)
                    ResonantText(GenreTilePresentation.title(genre), style: .display5, color: ResonantColors.ink)
                        .lineLimit(1)
                        .help(genre.name)
                    ResonantText(GenreTilePresentation.countTitle(genre), style: .labelS, color: ResonantColors.ink2)
                        .lineLimit(1)
                }
                .padding(.leading, 16)
                .padding(.trailing, 64)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 104, alignment: .bottomLeading)
            }
            .clipped()
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(GenreTilePresentation.stripeColor(genre: genre, artwork: artwork))
                    .frame(width: GenreTilePresentation.stripeWidth)
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .resonantFocusable()
        .resonantKeyboardActivation(action: onTap)
        .accessibilityLabel("\(genre.name), \(GenreTilePresentation.countTitle(genre))")
    }
}
