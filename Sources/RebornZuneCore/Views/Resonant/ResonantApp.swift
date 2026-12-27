import SwiftUI
import SwiftData

enum ResonantChromePolicy {
    static func usesSelfContainedChrome(
        route: ResonantRouter.Route,
        hasResolvedDetailAlbum: Bool,
        libraryStatus: LibraryStatus?,
        needsLibraryFolder: Bool
    ) -> Bool {
        guard libraryStatus == nil, !needsLibraryFolder else { return false }
        if route == .home { return true }
        if case .album = route { return hasResolvedDetailAlbum }
        return false
    }

    static func showsSharedBackRow(
        route: ResonantRouter.Route,
        hasSelfContainedChrome: Bool,
        isNotFound: Bool
    ) -> Bool {
        guard !hasSelfContainedChrome, !isNotFound else { return false }
        if case .genre = route { return false }
        return ResonantDetailEscapePolicy.fallbackRoute(for: route) != nil
    }
}

@MainActor
public struct ResonantApp: View {
    let engine: PlaybackEngine
    let library: ResonantLibrary
    let tiles: [TileWallEntry]
    let lightingAnimator: LightingAnimator?
    let density: ResonantDensity
    let needsLibraryFolder: Bool
    let onPickFolder: () -> Void
    let libraryStatus: LibraryStatus?
    let scanBanner: String?
    let onRetry: () -> Void
    let onGrantAccess: (() -> Void)?
    let usesStoreBrowsing: Bool
    let loadedTrackCount: Int
    let totalTrackCount: Int?
    let hasMoreTracks: Bool
    let onLoadMore: () -> Void
    let onBrowse: (LibraryTrackQuery) async -> Void
    let resolveAlbum: (Album) async -> Album?
    let resolveArtist: (Artist) async -> Artist?
    let resolveTracks: (([String]) async -> [Music])?
    let resolveTrackPickerTracks: ((String) async -> [Music])?
    let trackAvailability: ((Music) async -> TrackAvailability)?
    let searchClient: LibrarySearchClient?
    let committedRevision: Int
    let isScanning: Bool

    @State private var router: ResonantRouter
    @State private var searchController: LibrarySearchController
    let playlistInteraction: PlaylistInteractionState
    @State private var resolvedAlbums: [String: Album] = [:]
    @State private var resolvedArtists: [String: Artist] = [:]
    @State private var upNextInteraction = UpNextInteractionState()
    @State private var scrubberGeometry = MiniPlayerScrubberGeometry()
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \StoredPlaylist.createdAt, order: .reverse) private var playlists: [StoredPlaylist]

    public init(engine: PlaybackEngine,
                library: ResonantLibrary,
                tiles: [TileWallEntry],
                lightingAnimator: LightingAnimator?,
                density: ResonantDensity = .cozy,
                needsLibraryFolder: Bool = false,
                onPickFolder: @escaping () -> Void = {},
                libraryStatus: LibraryStatus? = nil,
                scanBanner: String? = nil,
                onRetry: @escaping () -> Void = {},
                onGrantAccess: (() -> Void)? = nil,
                router: ResonantRouter? = nil,
                playlistInteraction: PlaylistInteractionState? = nil,
                usesStoreBrowsing: Bool = false,
                loadedTrackCount: Int = 0,
                totalTrackCount: Int? = nil,
                hasMoreTracks: Bool = false,
                onLoadMore: @escaping () -> Void = {},
                onBrowse: @escaping (LibraryTrackQuery) async -> Void = { _ in },
                resolveAlbum: @escaping (Album) async -> Album? = { $0 },
                resolveArtist: @escaping (Artist) async -> Artist? = { $0 },
                resolveTracks: (([String]) async -> [Music])? = nil,
                resolveTrackPickerTracks: ((String) async -> [Music])? = nil,
                trackAvailability: ((Music) async -> TrackAvailability)? = nil,
                searchClient: LibrarySearchClient? = nil,
                committedRevision: Int = 0,
                isScanning: Bool = false) {
        self.engine = engine
        self.library = library
        self.tiles = tiles
        self.lightingAnimator = lightingAnimator
        self.density = density
        self.needsLibraryFolder = needsLibraryFolder
        self.onPickFolder = onPickFolder
        self.libraryStatus = libraryStatus
        self.scanBanner = scanBanner
        self.onRetry = onRetry
        self.onGrantAccess = onGrantAccess
        let searchController = LibrarySearchController(
            search: { query in
                if let searchClient { return try await searchClient.search(query) }
                return LibrarySearchResults()
            },
            genres: {
                if let searchClient { return try await searchClient.genres() }
                return []
            })
        let router = router ?? ResonantRouter(initial: ResonantRouter.envInitialRoute())
        _router = State(initialValue: router)
        _searchController = State(initialValue: searchController)
        self.playlistInteraction = playlistInteraction ?? PlaylistInteractionState()
        self.usesStoreBrowsing = usesStoreBrowsing
        self.loadedTrackCount = loadedTrackCount
        self.totalTrackCount = totalTrackCount
        self.hasMoreTracks = hasMoreTracks
        self.onLoadMore = onLoadMore
        self.onBrowse = onBrowse
        self.resolveAlbum = resolveAlbum
        self.resolveArtist = resolveArtist
        self.resolveTracks = resolveTracks
        self.resolveTrackPickerTracks = resolveTrackPickerTracks
        self.trackAvailability = trackAvailability
        self.searchClient = searchClient
        self.committedRevision = committedRevision
        self.isScanning = isScanning
    }

    private func openAlbum(_ album: Album) {
        let request = router.beginDetailNavigation()
        Task {
            let resolved = await resolveAlbum(album) ?? album
            let complete = ResonantDetailRouteResolver.completeAlbum(
                resolved, resolved: resolvedAlbums, library: library)
            guard router.isCurrentDetailNavigation(request) else { return }
            resolvedAlbums[complete.id] = complete
            router.go(.album(complete.id))
        }
    }

    private func openArtist(_ artist: Artist) {
        let request = router.beginDetailNavigation()
        Task {
            let resolved = await resolveArtist(artist) ?? artist
            guard router.isCurrentDetailNavigation(request) else { return }
            resolvedArtists[resolved.name] = resolved
            router.go(.artist(resolved.name))
        }
    }

    private func openArtist(named name: String) {
        openArtist(ResonantDetailRouteResolver.artistReference(
            name: name, resolved: resolvedArtists, library: library))
    }

    private func goBack(to fallback: ResonantRouter.Route) {
        if router.canGoBack { router.back() }
        else { router.go(fallback) }
    }

    private func playAlbum(_ album: Album) {
        Task {
            let resolved = await resolveAlbum(album) ?? album
            engine.setQueue(resolved.tracks)
            engine.play()
        }
    }

    private func playPlaylist(_ playlist: StoredPlaylist) {
        Task {
            let orderedEntries = playlistStore.orderedEntries(for: playlist)
            let tracks: [Music]
            if let resolveTracks {
                tracks = await resolveTracks(orderedEntries.map(\.resolvedTrackID))
            } else {
                tracks = library.albums.flatMap(\.tracks)
            }
            let resolved = PlaylistTrackResolution.resolvedEntries(
                entries: orderedEntries, availableTracks: tracks)
            guard !resolved.isEmpty else { return }
            engine.setQueue(
                resolved.map(\.track), sourceEntryIDs: resolved.map(\.id))
            engine.play()
        }
    }

    private var spacing: ResonantSpacing { ResonantSpacing.for(density) }
    private var playlistStore: PlaylistStore { PlaylistStore(modelContext: modelContext) }
    private var playlistActions: PlaylistActions {
        PlaylistActions(
            playlists: playlists,
            onAdd: { tracks, playlist in addTracks(tracks, to: playlist) },
            onNew: { tracks in
                playlistInteraction.requestCreate(
                    trackIDs: tracks.map(\.id), opensAfterCreation: false)
            })
    }

    @discardableResult
    private func addTracks(_ tracks: [Music], to playlist: StoredPlaylist) -> Bool {
        do {
            try playlistStore.addTracks(tracks.map(\.id), to: playlist)
            playlistInteraction.showAddedFeedback(to: playlist.name)
            return true
        } catch {
            reportPlaylistError("Couldn’t add tracks to \(playlist.name)", error: error)
            return false
        }
    }

    private func reportPlaylistError(_ action: String, error: Error) {
        #if DEBUG
        print("Playlist operation failed: \(action): \(error)")
        #endif
        playlistInteraction.showError("\(action). \(error.localizedDescription)")
    }

    private var upNext: [Music] { engine.upNext }

    public var body: some View {
        innerBody
            .preferredColorScheme(.dark)
            .environment(
                \.resonantScrubberTabAction,
                MiniPlayerTabPolicy.action(for: router.route) { router.requestPlaylistFocus() }
            )
            .onAppear { router.searchController = searchController }
            .onChange(of: engine.playbackError) { _, error in
                if let error {
                    playlistInteraction.showError("Couldn’t play the current song. \(error)")
                }
            }
            .task { await runAutoNav() }
            .task {
                #if DEBUG
                if let query = ProcessInfo.processInfo.environment["REBORN_ZUNE_DEBUG_SEARCH_QUERY"] {
                    searchController.updateQuery(query)
                }
                #endif
            }
            .task {
                guard usesStoreBrowsing else { return }
                if router.route == .albums {
                    await onBrowse(LibraryTrackQuery(sort: router.albumsSort.trackSort))
                } else if router.route == .artists {
                    await onBrowse(LibraryTrackQuery(sort: .artist))
                }
            }
            .onChange(of: committedRevision) { _, _ in
                Task { await searchController.refreshForLibraryUpdate() }
            }
            .onChange(of: router.route) { previous, current in
                guard usesStoreBrowsing else { return }
                if current == .artists && previous.pivot != .artists {
                    Task { await onBrowse(LibraryTrackQuery(sort: .artist)) }
                } else if current == .albums && previous.pivot != .albums {
                    Task { await onBrowse(LibraryTrackQuery(sort: router.albumsSort.trackSort)) }
                } else if previous == .search && current != .search {
                    Task { await onBrowse(LibraryTrackQuery()) }
                }
            }
    }

    /// DEBUG perf hook: `REBORN_ZUNE_DEBUG_AUTO_NAV=<route>:<delaySeconds>`
    /// navigates to the route after the delay — used with
    /// `REBORN_ZUNE_DEBUG_PERF=1` to measure main→tile-wall cold-entry cost
    /// without Accessibility permissions.
    private func runAutoNav() async {
        guard let raw = ProcessInfo.processInfo.environment["REBORN_ZUNE_DEBUG_AUTO_NAV"] else { return }
        let parts = raw.split(separator: ":", maxSplits: 1).map(String.init)
        let delay = parts.count > 1 ? Double(parts[1]) ?? 3 : 3
        try? await Task.sleep(nanoseconds: UInt64(max(0, delay) * 1_000_000_000))
        guard !Task.isCancelled, let route = ResonantRouter.parse(parts[0]) else { return }
        router.go(route)
    }

    private var currentDetailAlbum: Album? {
        guard case .album(let id) = router.route else { return nil }
        return ResonantDetailRouteResolver.album(id: id, resolved: resolvedAlbums, library: library)
    }

    private var hasSelfContainedChrome: Bool {
        ResonantChromePolicy.usesSelfContainedChrome(
            route: router.route,
            hasResolvedDetailAlbum: currentDetailAlbum != nil,
            libraryStatus: libraryStatus,
            needsLibraryFolder: needsLibraryFolder)
    }

    private var isNotFoundRoute: Bool {
        guard libraryStatus == nil, !needsLibraryFolder else { return false }
        switch router.route {
        case .album:
            return currentDetailAlbum == nil
        case .artist(let name):
            return ResonantDetailRouteResolver.artist(
                name: name, resolved: resolvedArtists, library: library) == nil
        case .playlist(let id):
            return !playlists.contains { $0.id.uuidString == id }
        case .genre:
            return searchClient == nil
        default:
            return false
        }
    }

    private var showsSharedBackRow: Bool {
        ResonantChromePolicy.showsSharedBackRow(
            route: router.route,
            hasSelfContainedChrome: hasSelfContainedChrome,
            isNotFound: isNotFoundRoute
        )
    }

    @ViewBuilder
    private var innerBody: some View {
        ZStack {
            ResonantColors.paper.ignoresSafeArea()

            // macOS: the MiniPlayer is pinned to the window's bottom
            // edge via safeAreaInset so shrinking the window HEIGHT can
            // never push it off-screen (a VStack sibling gets pushed out
            // whenever the content's fixed-height chain exceeds the
            // window — the content scales with window WIDTH, so a
            // wide-but-short window overflows). Overflow now compresses
            // the content's safe area instead.
            VStack(spacing: 0) {
                if router.route != .nowPlaying && !hasSelfContainedChrome {
                    PivotNav(router: router, spacing: spacing)
                }
                if showsSharedBackRow, let fallback = ResonantDetailEscapePolicy.fallbackRoute(for: router.route) {
                    ResonantBackRow(
                        destination: router.backLabel?.lowercased() ?? fallback.label.lowercased(),
                        action: { goBack(to: fallback) },
                        accessibilityIdentifier: router.route.pivot == .search
                            ? "genre-back-button" : "detail-back-button")
                }
                if let scanBanner {
                    ScanBanner(message: scanBanner, onRetry: onRetry, onGrantAccess: onGrantAccess)
                }
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if router.route != .nowPlaying {
                    miniPlayer
                        .frame(height: ResonantWindowTokens.miniPlayerHeight)
                }
            }

            VStack {
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: ResonantWindowTokens.titlebarDragHeight)
                    .contentShape(Rectangle())
                    .gesture(WindowDragGesture())
                    .accessibilityIdentifier("window-drag-safe-area")
                Spacer(minLength: 0)
            }

            if let feedback = playlistInteraction.feedback {
                VStack {
                    Spacer()
                    MacPlaylistFeedback(feedback: feedback, interaction: playlistInteraction)
                        .padding(.bottom, 92)
                }
                .transition(.opacity)
            }
        }
        .sheet(item: playlistSheetRoute) { route in
            playlistSheet(route)
                .presentationBackground(ResonantColors.surfaceElevated)
                .presentationCornerRadius(0)
        }
        .background(ResonantEscapeKeyMonitor(
            isActive: ResonantDetailEscapePolicy.allowsEscape(
                route: router.route,
                isPresentingSheet: playlistInteraction.isPresentingSheet),
            isSuppressed: { eventTimestamp in AlbumMenuPresentationState.shared.shouldSuppressEscape(eventTimestamp: eventTimestamp) },
            onEscape: handleDetailEscape))
    }

    private func handleDetailEscape() {
        guard ResonantDetailEscapePolicy.allowsEscape(
            route: router.route,
            isPresentingSheet: playlistInteraction.isPresentingSheet,
            isPresentingMenu: AlbumMenuPresentationState.shared.isOpen),
            let fallback = ResonantDetailEscapePolicy.fallbackRoute(for: router.route)
        else { return }
        goBack(to: fallback)
    }

    private var playlistSheetRoute: Binding<MacPlaylistSheetRoute?> {
        Binding(
            get: {
                if let request = playlistInteraction.createRequest { return .create(request) }
                if let request = playlistInteraction.renameRequest { return .rename(request) }
                if let id = playlistInteraction.deletePlaylistID { return .delete(id) }
                if let id = playlistInteraction.trackPickerPlaylistID { return .trackPicker(id) }
                return nil
            },
            set: { if $0 == nil { playlistInteraction.cancelSheets() } }
        )
    }

    @ViewBuilder
    private func playlistSheet(_ route: MacPlaylistSheetRoute) -> some View {
        switch route {
        case .create(let request):
            MacPlaylistNameSheet(
                title: "New Playlist", confirmation: "Create",
                onCancel: playlistInteraction.cancelSheets,
                onConfirm: { name in
                    do {
                        let playlist = try playlistStore.createPlaylist(named: name)
                        if !request.trackIDs.isEmpty {
                            try playlistStore.addTracks(request.trackIDs, to: playlist)
                        }
                        playlistInteraction.completeCreation(with: playlist.id, router: router)
                        playlistInteraction.showCreationFeedback(
                            to: playlist.name, trackCount: request.trackIDs.count)
                    } catch {
                        reportPlaylistError("Couldn’t create the Playlist", error: error)
                    }
                })
        case .rename(let request):
            if let playlist = playlists.first(where: { $0.id == request.playlistID }) {
                MacPlaylistNameSheet(
                    title: "Rename Playlist", confirmation: "Rename", initialName: request.currentName,
                    onCancel: playlistInteraction.cancelSheets,
                    onConfirm: { name in
                        do {
                            try playlistStore.renamePlaylist(playlist, to: name)
                            playlistInteraction.cancelSheets()
                            playlistInteraction.showConfirmation("Renamed to \(name)")
                        } catch {
                            reportPlaylistError("Couldn’t rename the Playlist", error: error)
                        }
                    })
            } else {
                ResonantText("This Playlist no longer exists.", style: .bodyL, color: ResonantColors.ink2)
                    .padding(32)
            }
        case .delete(let playlistID):
            if let playlist = playlists.first(where: { $0.id == playlistID }) {
                MacDeletePlaylistSheet(
                    playlistName: playlist.name,
                    trackCount: playlistStore.orderedEntries(for: playlist).count,
                    onCancel: playlistInteraction.cancelSheets,
                    onDelete: {
                        do {
                            let snapshot = try playlistStore.deletePlaylist(playlist)
                            playlistInteraction.completeDeletion(router: router)
                            playlistInteraction.showUndoableFeedback("Deleted \(snapshot.name)") {
                                do {
                                    try playlistStore.restorePlaylist(snapshot)
                                    playlistInteraction.showConfirmation("Restored \(snapshot.name)")
                                } catch {
                                    reportPlaylistError("Couldn’t restore \(snapshot.name)", error: error)
                                }
                            }
                        } catch {
                            reportPlaylistError("Couldn’t delete \(playlist.name)", error: error)
                        }
                    })
            } else {
                ResonantText("This Playlist no longer exists.", style: .bodyL, color: ResonantColors.ink2)
                    .padding(32)
            }
        case .trackPicker(let playlistID):
            if let playlist = playlists.first(where: { $0.id == playlistID }) {
                PlaylistTrackPickerSheet(
                    loadTracks: {
                        if let resolveTrackPickerTracks {
                            return await resolveTrackPickerTracks("")
                        }
                        return library.albums.flatMap(\.tracks)
                    },
                    onCancel: playlistInteraction.cancelSheets,
                    onAdd: { tracks in
                        if addTracks(tracks, to: playlist) {
                            playlistInteraction.cancelSheets()
                        }
                    })
            } else {
                ResonantText("This Playlist no longer exists.", style: .bodyL, color: ResonantColors.ink2)
                    .padding(32)
            }
        }
    }

    private var miniPlayer: some View {
        MiniPlayer(engine: engine,
                   spacing: spacing,
                   upNext: upNext.first,
                   onOpenNowPlaying: { router.go(.nowPlaying) },
                   onOpenUpNext: {
                       router.go(.nowPlaying)
                       upNextInteraction.open()
                   },
                   scrubberGeometry: scrubberGeometry)
    }

    @ViewBuilder
    private var content: some View {
        if router.route == .nowPlaying {
            NowPlayingScreen(tiles: tiles,
                             lightingAnimator: lightingAnimator,
                             engine: engine,
                             upNext: upNext,
                             spacing: spacing,
                             upNextInteraction: $upNextInteraction,
                             onBack: { router.back() },
                             onSaveUpNext: { playlistInteraction.requestSaveUpNext(engine.upNext) },
                             isEscapeActive: !playlistInteraction.isPresentingSheet)
        } else if router.route == .search {
            searchRoute
        } else if let libraryStatus {
            LibraryStatusView(status: libraryStatus, onRetry: onRetry, onPickFolder: onPickFolder,
                              onGrantAccess: onGrantAccess)
        } else if needsLibraryFolder {
            FolderEmptyState(onPickFolder: onPickFolder)
        } else {
            switch router.route {
            case .home:
                HomeScreen(library: library,
                           spacing: spacing,
                           engine: engine,
                           router: router,
                           onOpen: openAlbum,
                           onArtist: openArtist,
                           onPlayAlbum: playAlbum,
                           isInteractionBlocked: playlistInteraction.isPresentingSheet,
                           scrubberGeometry: scrubberGeometry)
            case .albums:
                AlbumsScreen(library: library, spacing: spacing,
                             router: router,
                             totalTrackCount: totalTrackCount,
                             hasMoreTracks: hasMoreTracks,
                             loadedTrackCount: loadedTrackCount,
                             usesStoreOrdering: usesStoreBrowsing,
                             onLoadMore: onLoadMore,
                             onSort: { sort in
                                 await onBrowse(LibraryTrackQuery(sort: sort.trackSort))
                             },
                             onOpen: openAlbum,
                             onPlay: playAlbum)
            case .album(let id):
                if let album = ResonantDetailRouteResolver.album(
                    id: id, resolved: resolvedAlbums, library: library) {
                    AlbumScreen(album: album, spacing: spacing, engine: engine,
                                router: router,
                                onBack: { goBack(to: .albums) },
                                onArtist: openArtist(named:),
                                playlistActions: playlistActions,
                                trackAvailability: trackAvailability)
                } else {
                    ResonantNotFoundView(
                        entity: .album,
                        itemDescription: "The album “\(id)” is missing or no longer exists in your Library. Its files may have moved or a Library Source was disconnected.",
                        onBack: { goBack(to: .albums) },
                        onOpenCollection: { router.go(.albums) })
                }
            case .playlists:
                PlaylistsScreen(
                    library: library, spacing: spacing,
                    onOpen: { router.go(.playlist($0.id.uuidString)) },
                    onPlay: playPlaylist,
                    onCreateTapped: {
                        playlistInteraction.requestCreate(opensAfterCreation: true)
                    },
                    onRename: { playlist in
                        playlistInteraction.requestRename(
                            playlistID: playlist.id, currentName: playlist.name)
                    },
                    onDelete: { playlistInteraction.requestDeletion(playlistID: $0.id) },
                    resolveTracks: resolveTracks)
            case .playlist(let id):
                PlaylistByIDScreen(
                    idString: id,
                    library: library,
                    spacing: spacing,
                    engine: engine,
                    router: router,
                    focusRequestID: router.playlistFocusRequestID,
                    isPresentingSheet: playlistInteraction.isPresentingSheet,
                    resolveTracks: resolveTracks,
                    playlistActions: playlistActions,
                    onBack: { goBack(to: .playlists) },
                    onOpenCollection: { router.go(.playlists) },
                    onAddTracks: { playlistInteraction.requestTrackPicker(playlistID: UUID(uuidString: id) ?? UUID()) },
                    onRename: { playlist in
                        playlistInteraction.requestRename(
                            playlistID: playlist.id, currentName: playlist.name)
                    },
                    onDelete: { playlistInteraction.requestDeletion(playlistID: $0.id) },
                    onRemoveEntry: { playlist, entry in
                        do {
                            let snapshot = try playlistStore.removeEntry(entry, from: playlist)
                            playlistInteraction.showUndoableFeedback("Removed a track from \(playlist.name)") {
                                do {
                                    try playlistStore.restoreEntry(snapshot, to: playlist)
                                    playlistInteraction.showConfirmation("Track restored to \(playlist.name)")
                                } catch {
                                    reportPlaylistError("Couldn’t restore the track", error: error)
                                }
                            }
                        } catch {
                            reportPlaylistError("Couldn’t remove the track", error: error)
                        }
                    },
                    onMoveEntry: { playlist, entry, destination in
                        do {
                            try playlistStore.moveEntry(entry, to: destination, in: playlist)
                        } catch {
                            reportPlaylistError("Couldn’t save the new track order", error: error)
                        }
                    },
                    onOpenAlbum: openAlbum,
                    onOpenArtist: openArtist(named:),
                    trackAvailability: trackAvailability)
            case .artists:
                MacArtistsScreen(library: library, spacing: spacing,
                                 hasMoreTracks: hasMoreTracks,
                                 loadedTrackCount: loadedTrackCount,
                                 onLoadMore: onLoadMore,
                                 onOpen: openArtist)
            case .artist(let name):
                if let artist = ResonantDetailRouteResolver.artist(
                    name: name, resolved: resolvedArtists, library: library) {
                    MacArtistScreen(artist: artist, library: library, spacing: spacing, engine: engine,
                                    router: router,
                                    onAlbum: openAlbum,
                                    playlistActions: playlistActions,
                                    trackAvailability: trackAvailability)
                } else {
                    ResonantNotFoundView(
                        entity: .artist,
                        itemDescription: "The artist “\(name)” is missing or no longer exists in your Library. Its files may have moved or a Library Source was disconnected.",
                        onBack: { goBack(to: .artists) },
                        onOpenCollection: { router.go(.artists) })
                }
            case .search:
                searchRoute
            case .genre(let name):
                if let searchClient {
                    MacGenreResultsScreen(
                        genre: name,
                        client: searchClient,
                        engine: engine,
                        spacing: spacing,
                        playlistActions: playlistActions,
                        committedRevision: committedRevision,
                        onBack: { goBack(to: .search) },
                        onOpenAlbum: openAlbum,
                        onPlayAlbum: playAlbum
                    )
                } else {
                    ResonantNotFoundView(
                        entity: .genre,
                        itemDescription: "The genre “\(name)” is unavailable. Genre results require a Library search index.",
                        onBack: { goBack(to: .search) },
                        onOpenCollection: { router.go(.search) })
                }
            case .nowPlaying:
                EmptyView()
            }
        }
    }

    @ViewBuilder
    private var searchRoute: some View {
        if let searchClient {
            MacSearchScreen(
                controller: searchController, client: searchClient, engine: engine,
                spacing: spacing, router: router, playlistActions: playlistActions,
                libraryStatus: libraryStatus, isScanning: isScanning,
                totalTrackCount: totalTrackCount ?? 0, onRetryLibrary: onRetry,
                onOpenAlbum: openAlbum, onOpenArtist: openArtist, onPlayAlbum: playAlbum)
        } else {
            legacySearchRoute
        }
    }

    private var legacySearchRoute: some View {
        SearchScreen(library: library, spacing: spacing, router: router,
                     totalTrackCount: totalTrackCount,
                     hasMoreTracks: hasMoreTracks,
                     loadedTrackCount: loadedTrackCount,
                     usesStoreBrowsing: usesStoreBrowsing,
                     onLoadMore: onLoadMore,
                     onSearch: { query in
                         await onBrowse(LibraryTrackQuery(searchText: query))
                     },
                     onOpen: openAlbum,
                     onPlay: playAlbum)
    }
}

private enum MacPlaylistSheetRoute: Identifiable {
    case create(CreatePlaylistRequest)
    case rename(RenamePlaylistRequest)
    case delete(UUID)
    case trackPicker(UUID)

    var id: String {
        switch self {
        case .create(let request):
            return "create-\(request.opensAfterCreation)-\(request.trackIDs.joined(separator: ","))"
        case .rename(let request): return "rename-\(request.playlistID.uuidString)"
        case .delete(let id): return "delete-\(id.uuidString)"
        case .trackPicker(let id): return "track-picker-\(id.uuidString)"
        }
    }
}

private struct PlaylistByIDScreen: View {
    let idString: String
    let library: ResonantLibrary
    let spacing: ResonantSpacing
    let engine: PlaybackEngine
    let router: ResonantRouter
    let focusRequestID: UInt
    let isPresentingSheet: Bool
    let resolveTracks: (([String]) async -> [Music])?
    let playlistActions: PlaylistActions?
    let onBack: () -> Void
    let onOpenCollection: () -> Void
    let onAddTracks: () -> Void
    let onRename: (StoredPlaylist) -> Void
    let onDelete: (StoredPlaylist) -> Void
    let onRemoveEntry: (StoredPlaylist, StoredPlaylistEntry) -> Void
    let onMoveEntry: (StoredPlaylist, StoredPlaylistEntry, Int) -> Void
    let onOpenAlbum: (Album) -> Void
    let onOpenArtist: (String) -> Void
    let trackAvailability: ((Music) async -> TrackAvailability)?
    @Query var playlists: [StoredPlaylist]
    @State private var resolvedLibrary: ResonantLibrary?
    @State private var resolvedEntryIDs: [String]?

    var body: some View {
        if let playlist = playlists.first(where: { $0.id.uuidString == idString }) {
            let entryIDs = PlaylistEntryOrdering.sorted(playlist.entries).map(\.resolvedTrackID)
            Group {
                if resolveTracks == nil || resolvedEntryIDs == entryIDs || resolvedLibrary != nil {
                    PlaylistScreen(
                        playlist: playlist,
                        library: resolveTracks == nil
                            ? library
                            : resolvedLibrary ?? ResonantLibrary(albums: [], artists: []),
                        spacing: spacing,
                        engine: engine,
                        router: router,
                        focusRequestID: focusRequestID,
                        isPresentingSheet: isPresentingSheet,
                        playlistActions: playlistActions,
                        onAddTracks: onAddTracks,
                        onRename: { onRename(playlist) },
                        onDelete: { onDelete(playlist) },
                        onRemoveEntry: onRemoveEntry,
                        onMoveEntry: onMoveEntry,
                        onOpenAlbum: onOpenAlbum,
                        onOpenArtist: onOpenArtist,
                        trackAvailability: trackAvailability
                    )
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .task(id: entryIDs) {
                resolvedEntryIDs = nil
                guard let resolveTracks else {
                    resolvedEntryIDs = entryIDs
                    return
                }
                guard !entryIDs.isEmpty else {
                    resolvedLibrary = ResonantLibrary(albums: [], artists: [])
                    resolvedEntryIDs = entryIDs
                    return
                }
                let tracks = await resolveTracks(entryIDs)
                let albums = await Task.detached { LibraryGrouping.albums(from: tracks) }.value
                resolvedLibrary = ResonantLibrary(albums: albums, artists: [])
                resolvedEntryIDs = entryIDs
            }
        } else {
            ResonantNotFoundView(
                entity: .playlist,
                itemDescription: "This Playlist is missing or no longer exists. It may have been removed from this Library.",
                onBack: onBack,
                onOpenCollection: onOpenCollection)
        }
    }
}

/// What the Library coordinator can honestly report when there is nothing
/// to browse. Never substitutes Demo Library content.
public enum LibraryStatus: Equatable, Sendable {
    case loading
    case empty(path: String)
    case failed(message: String)
}

enum ResonantDetailEscapePolicy {
    static func fallbackRoute(for route: ResonantRouter.Route) -> ResonantRouter.Route? {
        switch route {
        case .album: return .albums
        case .artist: return .artists
        case .genre: return .search
        case .playlist: return .playlists
        default: return nil
        }
    }

    static func allowsEscape(
        route: ResonantRouter.Route,
        isPresentingSheet: Bool,
        isPresentingMenu: Bool = false
    ) -> Bool {
        !isPresentingSheet && !isPresentingMenu && fallbackRoute(for: route) != nil
    }
}

/// Shown when a refresh failed but a previously committed Library is still
/// browsable and playing.
private struct ScanBanner: View {
    let message: String
    let onRetry: () -> Void
    let onGrantAccess: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            ResonantText(message, style: .body, color: ResonantColors.ink2)
                .lineLimit(2)
            Spacer(minLength: 12)
            if let onGrantAccess {
                ResonantButton("Grant Access…", variant: .ghost, size: .s, action: onGrantAccess)
            }
            ResonantButton("Retry", variant: .ghost, size: .s, action: onRetry)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
    }
}

enum ResonantStatusLayout {
    static func contentPadding(windowWidth: CGFloat) -> CGFloat {
        windowWidth < 1000 ? ResonantWindowTokens.compactGutter : 80
    }

    static func symbolSize(windowWidth: CGFloat) -> CGFloat {
        windowWidth < 1000 ? 64 : 88
    }
}

private struct LibraryStatusView: View {
    let status: LibraryStatus
    let onRetry: () -> Void
    let onPickFolder: () -> Void
    let onGrantAccess: (() -> Void)?
    @Environment(\.resonantWindowSize) private var windowSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ResonantStack().frame(
                    width: ResonantStatusLayout.symbolSize(windowWidth: windowSize.width),
                    height: ResonantStatusLayout.symbolSize(windowWidth: windowSize.width))
                switch status {
                case .loading:
                    ResonantText("RESONANT · SCANNING", style: .labelS, color: ResonantColors.accent)
                    ResonantText("Scanning your library…", style: .display3)
                    ProgressView().controlSize(.small)
                case .empty(let path):
                    ResonantText("RESONANT · YOUR LIBRARY IS EMPTY", style: .labelS, color: ResonantColors.accent)
                    ResonantText("No music found", style: .display2)
                    ResonantText("There are no supported audio files (MP3, M4A, MP4, AAC, FLAC, WAV, AIFF) in \(path). Add music to the folder, then scan again.", style: .bodyL, color: ResonantColors.ink2)
                        .frame(maxWidth: 540, alignment: .leading)
                    HStack(spacing: 18) {
                        retryButton("Scan again")
                        ResonantButton("Manage Sources", variant: .ghost, size: .s, action: onPickFolder)
                            .padding(.top, 8)
                    }
                case .failed(let message):
                    ResonantText("RESONANT · SCAN FAILED", style: .labelS, color: ResonantColors.accent)
                    ResonantText("Couldn’t read your library", style: .display3)
                    ResonantText(message, style: .bodyL, color: ResonantColors.ink2)
                        .frame(maxWidth: 540, alignment: .leading)
                    HStack(spacing: 18) {
                        retryButton("Retry")
                        if let onGrantAccess {
                            ResonantButton("Grant Access…", variant: .ghost, size: .s, action: onGrantAccess)
                                .padding(.top, 8)
                        }
                    }
                }
            }
            .padding(ResonantStatusLayout.contentPadding(windowWidth: windowSize.width))
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func retryButton(_ title: String) -> some View {
        ResonantButton(title, variant: .primary, size: .m, action: onRetry)
            .padding(.top, 8)
    }
}

private struct FolderEmptyState: View {
    let onPickFolder: () -> Void
    @Environment(\.resonantWindowSize) private var windowSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ResonantStack().frame(
                    width: ResonantStatusLayout.symbolSize(windowWidth: windowSize.width),
                    height: ResonantStatusLayout.symbolSize(windowWidth: windowSize.width))
                ResonantText("RESONANT · YOUR LIBRARY IS EMPTY", style: .labelS, color: ResonantColors.accent)
                ResonantText("Pick a folder", style: .display2)
                ResonantText("Resonant recursively scans the folder you choose and adds its supported audio files to your Library.", style: .bodyL, color: ResonantColors.ink2)
                    .frame(maxWidth: 540, alignment: .leading)
                HStack(spacing: 12) {
                    ResonantButton("Choose folder…", variant: .primary, size: .m, action: onPickFolder)
                }
                .padding(.top, 8)
            }
            .padding(ResonantStatusLayout.contentPadding(windowWidth: windowSize.width))
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
