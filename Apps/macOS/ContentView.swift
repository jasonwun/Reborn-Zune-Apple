import SwiftUI
import SwiftData
import AppKit
import RebornZuneCore
import UniformTypeIdentifiers

struct ContentView: View {
    let library: LibraryCoordinator
    let engine: PlaybackEngine
    let history: PlayHistory
    let router: ResonantRouter
    let playlistInteraction: PlaylistInteractionState
    let appDelegate: MacAppDelegate
    let queueStore: QueueStore

    var body: some View {
        #if DEBUG
        if let path = SnapshotHarness.requestedOutputPath {
            SnapshotView(outputPath: path)
        } else {
            ResonantHost(library: library, engine: engine, history: history,
                         router: router, playlistInteraction: playlistInteraction,
                         appDelegate: appDelegate, queueStore: queueStore)
        }
        #else
        ResonantHost(library: library, engine: engine, history: history,
                     router: router, playlistInteraction: playlistInteraction,
                     appDelegate: appDelegate, queueStore: queueStore)
        #endif
    }
}

#if DEBUG
private struct SnapshotView: View {
    let outputPath: String
    private let panelSize = CGSize(width: 1280, height: 720)

    var body: some View {
        TileWallView.staticSnapshot(
            tiles: SyntheticTiles.sample(),
            unitSize: 70,
            frozenTime: SnapshotHarness.requestedSnapshotTime,
            panelSize: panelSize
        )
        .frame(width: panelSize.width, height: panelSize.height)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                let view = TileWallView.staticSnapshot(
                    tiles: SyntheticTiles.sample(),
                    unitSize: 70,
                    frozenTime: SnapshotHarness.requestedSnapshotTime,
                    panelSize: panelSize
                )
                _ = SnapshotHarness.render(
                    view,
                    size: panelSize,
                    outputPath: outputPath
                )
                exit(0)
            }
        }
    }
}
#endif

#if DEBUG
@MainActor
private func demoSearchClient(library: ResonantLibrary) -> LibrarySearchClient {
    let tracks = library.albums.flatMap(\.tracks)
    let ids = tracks.indices.map { index in
        UUID(uuidString: String(format: "00000000-0000-0000-0000-%012x", index + 1))!
    }
    let snapshots = tracks.enumerated().map { index, track in
        TrackSnapshot(
            id: ids[index], path: track.url.path, sourcePath: "/demo",
            modificationDate: Date(timeIntervalSince1970: 1), fileSize: 1,
            volumeID: nil, fileID: nil, title: track.title, artist: track.artist,
            albumArtist: track.albumArtist, albumTitle: track.albumTitle, year: track.year,
            duration: track.duration, hasArtwork: track.artworkData != nil,
            metadataVersion: currentMetadataVersion, trackNumber: track.trackNumber,
            discNumber: track.discNumber, genre: track.genre
        )
    }
    let tracksByID = Dictionary(uniqueKeysWithValues: zip(ids, tracks))
    let snapshotsByTrackID = Dictionary(uniqueKeysWithValues: zip(tracks.map(\.id), snapshots))

    func makeResults(from matching: [Music]) -> LibrarySearchResults {
        let albums = LibraryGrouping.albums(from: matching)
        let artists = LibraryGrouping.artists(from: albums)
        return LibrarySearchResults(
            songs: matching.compactMap { snapshotsByTrackID[$0.id] },
            artists: artists.map {
                LibrarySearchArtist(id: $0.id, name: $0.name, albumCount: $0.albums.count, genre: $0.genre)
            },
            albums: albums.map {
                LibrarySearchAlbum(
                    id: $0.id, title: $0.title, albumArtist: $0.albumArtist,
                    year: $0.year, genre: $0.genre,
                    artworkTrackID: $0.tracks.first.flatMap { track in
                        tracks.firstIndex(of: track).map { ids[$0] }
                    }
                )
            }
        )
    }

    return LibrarySearchClient(
        search: { query in
            let tokens = LibrarySearchNormalizer.tokens(for: query)
            return makeResults(from: tracks.filter { track in
                let fields = [track.title, track.artist, track.albumArtist, track.albumTitle, track.genre]
                    .compactMap { $0 }.map(LibrarySearchNormalizer.normalize)
                return tokens.allSatisfy { token in fields.contains(where: { $0.contains(token) }) }
            })
        },
        genres: {
            let names = Set(tracks.compactMap(\.genre))
            return names.sorted().map { name in
                let matching = tracks.filter { $0.genre == name }
                let artworkTrack = matching.first { $0.artworkData != nil }
                let artworkID = artworkTrack.flatMap { track in
                    tracks.firstIndex(of: track).map { ids[$0] }
                }
                return LibrarySearchGenre(
                    name: name,
                    count: matching.count,
                    albumCount: LibraryGrouping.albums(from: matching).count,
                    artworkTrackID: artworkID
                )
            }
        },
        genreResults: { genre in
            let normalized = LibrarySearchNormalizer.normalize(genre)
            return makeResults(from: tracks.filter {
                $0.genre.map(LibrarySearchNormalizer.normalize) == normalized
            })
        },
        music: { snapshots in snapshots.compactMap { tracksByID[$0.id] } },
        artwork: { requested in
            Dictionary(uniqueKeysWithValues: requested.compactMap { id in
                tracksByID[id]?.artworkData.map { (id, $0) }
            })
        }
    )
}
#endif

@MainActor
private struct ResonantHost: View {
    let library: LibraryCoordinator
    let engine: PlaybackEngine
    let history: PlayHistory
    let router: ResonantRouter
    let playlistInteraction: PlaylistInteractionState
    let appDelegate: MacAppDelegate
    let queueStore: QueueStore
    @Environment(\.openSettings) private var openSettings
    @Environment(\.modelContext) private var modelContext
    /// Hardware screen size backing the M15.1 screen-fixed scale tokens.
    /// Re-derived only when the window moves to another screen — never
    /// on window resize. M16.3: initialized synchronously (was a
    /// 1440×900 placeholder until `.task` ran) so the tile wall's
    /// first-layout freeze never sees a stale screen size.
    @State private var screenSize = NSScreen.main?.frame.size ?? CGSize(width: 1440, height: 900)
    @State private var grantError: String?
    @State private var resonantLibrary = ResonantHost.initialPresentationLibrary
    @State private var libraryTiles = MusicTileBuilder.tiles(
        from: ResonantHost.initialPresentationLibrary.albums.flatMap(\.tracks))
    @State private var derivationTask: Task<Void, Never>?

    private static var usesDemoLibrary: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["REBORN_ZUNE_DEBUG_DEMO_LIBRARY"] == "1"
        #else
        false
        #endif
    }

    private static var initialPresentationLibrary: ResonantLibrary {
        usesDemoLibrary
            ? ResonantLibrary.from(tracks: ResonantDemoLibrary.makeMusic())
            : ResonantLibrary(albums: [], artists: [])
    }

    var body: some View {
        let _ = PerfProbe.once("app.body")
        let lighting: LightingAnimator? =
            ProcessInfo.processInfo.environment["REBORN_ZUNE_DEBUG_NO_LIGHTING"] == "1"
            ? nil
            : LightingAnimator()

        let tilesToShow = !Self.usesDemoLibrary && library.totalTrackCount == 0
            ? SyntheticTiles.sample(count: 250)
            : libraryTiles

        let status: LibraryStatus? = {
            if Self.usesDemoLibrary { return nil }
            switch library.phase {
            case .ready: return nil
            case .loading: return .loading
            case .empty: return library.sources.isEmpty ? nil : .empty(path: library.sourcePath)
            case .failed: return .failed(message: library.scanError ?? "The scan did not finish.")
            }
        }()
        let banner: String? = status == nil ? library.scanError : nil

        // M15.1: size tokens are fixed per screen (`.mac(screen:)`);
        // the live window size goes to `resonantWindowSize`, which views
        // use for discrete reflow decisions only (never as a multiplier).
        let topExtension: Edge.Set = .top
        GeometryReader { proxy in
            ResonantApp(
                engine: engine,
                library: resonantLibrary,
                tiles: tilesToShow,
                lightingAnimator: lighting,
                density: .cozy,
                needsLibraryFolder: !Self.usesDemoLibrary && library.sources.isEmpty && status == nil,
                onPickFolder: { openSettings() },
                libraryStatus: status,
                scanBanner: banner,
                onRetry: { Task { await library.retry() } },
                onGrantAccess: library.sourcePathsRequiringAuthorization.isEmpty
                    ? nil
                    : { grantAccess() },
                router: router,
                playlistInteraction: playlistInteraction,
                usesStoreBrowsing: !Self.usesDemoLibrary,
                loadedTrackCount: library.tracks.count,
                totalTrackCount: Self.usesDemoLibrary
                    ? resonantLibrary.albums.flatMap(\.tracks).count
                    : library.totalTrackCount,
                hasMoreTracks: library.hasMoreTracks,
                onLoadMore: { Task { await library.loadNextPage() } },
                onBrowse: { query in await library.browse(matching: query) },
                resolveAlbum: { album in await library.loadAlbum(album) },
                resolveArtist: { artist in await library.loadArtist(artist) },
                resolveTracks: { ids in
                    if Self.usesDemoLibrary {
                        return resonantLibrary.albums.flatMap(\.tracks).filter { ids.contains($0.id) }
                    }
                    return await library.loadTracks(withIDs: ids)
                },
                resolveTrackPickerTracks: { query in
                    if Self.usesDemoLibrary {
                        return resonantLibrary.albums.flatMap(\.tracks).filter {
                            query.isEmpty || $0.title.localizedCaseInsensitiveContains(query)
                        }
                    }
                    return await library.trackPickerTracks(matching: query)
                },
                trackAvailability: { track in
                    if Self.usesDemoLibrary {
                        if track.id == ProcessInfo.processInfo.environment["REBORN_ZUNE_DEBUG_MISSING_TRACK_ID"] {
                            return .missing
                        }
                        return .unknown
                    }
                    return await library.trackAvailability(for: track)
                },
                searchClient: Self.usesDemoLibrary ? demoSearchClient(library: resonantLibrary) : LibrarySearchClient(
                    search: { query in try await library.search(matching: query) },
                    genres: { try await library.searchGenres() },
                    genreResults: { name in try await library.searchGenre(named: name) },
                    music: { snapshots in await library.searchMusic(from: snapshots) },
                    artwork: { ids in await library.searchArtwork(for: ids) }
                ),
                committedRevision: library.committedRevision,
                isScanning: library.isScanning
            )
            .environment(\.resonantLayout, .mac(screen: screenSize))
            .environment(\.resonantWindowSize, proxy.size)
            .environment(\.resonantScreenSize, screenSize)
        }
        .ignoresSafeArea(.container, edges: topExtension)
        .background(WindowSizeAccessor(targetSize: Self.initialWindowTarget))
        .background(WindowChromeConfigurator())
        .alert("Library Access", isPresented: Binding(
            get: { grantError != nil },
            set: { if !$0 { grantError = nil } }
        )) {
            Button("OK") {}
        } message: {
            Text(grantError ?? "")
        }
        .onReceive(NotificationCenter.default.publisher(
            for: NSWindow.didChangeScreenNotification)) { _ in
            updateScreenSize()
        }
        .onChange(of: library.tracks) { _, tracks in
            guard !Self.usesDemoLibrary else { return }
            derivePresentation(from: tracks)
        }
        .onChange(of: library.committedRevision) { _, _ in
            let queuedIDs = Set(engine.queue.map(\.id))
            Task {
                let existing = await library.existingTrackIDs(among: queuedIDs)
                engine.removeTracks(withIDs: queuedIDs.subtracting(existing))
            }
        }
        .onReceive(NotificationCenter.default.publisher(
            for: NSApplication.willTerminateNotification)) { _ in
            engine.pause()
            try? queueStore.save(engine.persistenceSnapshot)
        }
        .task {
            updateScreenSize()
            appDelegate.configureDock(engine: engine, recentTracks: {
                (try? history.recentTracks()) ?? []
            })
            var didChangeQueueDuringScan = false
            var lastSnapshot = engine.persistenceSnapshot
            engine.queuePersistenceHandler = { snapshot in
                guard snapshot != lastSnapshot else { return }
                didChangeQueueDuringScan = true
                lastSnapshot = snapshot
                try? queueStore.save(snapshot)
            }
            let savedSnapshot = try? queueStore.load()
            if !Self.usesDemoLibrary {
                await library.start()
                if let path = await library.consumeInitialAuthorizationRequest() {
                    grantAccess(to: path)
                }
            }
            #if DEBUG
            seedDebugQueueIfNeeded()
            showDebugUndoToastIfNeeded()
            #endif
            if !didChangeQueueDuringScan, let snapshot = savedSnapshot {
                let ids = Set(snapshot.originalTrackIDs + snapshot.activeTrackIDs).map(\.uuidString)
                let tracks = await library.loadTracks(withIDs: ids)
                let tracksByID = Dictionary(uniqueKeysWithValues: tracks.map { ($0.id, $0) })
                engine.restoreQueue(snapshot) { tracksByID[$0.uuidString] }
            }
            // Drop unresolved references from the persisted Queue after restoration.
            try? queueStore.save(engine.persistenceSnapshot)
        }
    }

    /// Album/Artist grouping and image decoding can grow with the number of
    /// explicitly loaded pages. Keep both off the main thread, then publish
    /// one immutable presentation snapshot for SwiftUI.
    private func derivePresentation(from tracks: [Music]) {
        derivationTask?.cancel()
        derivationTask = Task {
            let derived = await Task.detached(priority: .userInitiated) {
                let albums = LibraryGrouping.albums(from: tracks)
                return (albums, LibraryGrouping.artists(from: albums), MusicTileBuilder.tiles(from: tracks))
            }.value
            guard !Task.isCancelled else { return }
            resonantLibrary = ResonantLibrary(albums: derived.0, artists: derived.1)
            libraryTiles = derived.2
        }
    }

    private func grantAccess() {
        guard let path = library.sourcePathsRequiringAuthorization.sorted().first else { return }
        grantAccess(to: path)
    }

    private func grantAccess(to path: String) {
        MacLibraryAuthorization.requestAccess(to: path, library: library) { grantError = $0 }
    }

    #if DEBUG
    private func seedDebugQueueIfNeeded() {
        guard Self.usesDemoLibrary,
              ProcessInfo.processInfo.environment["REBORN_ZUNE_DEBUG_QUEUE"] == "1" else { return }
        let tracks = Array(resonantLibrary.albums.flatMap(\.tracks).prefix(8))
        if ProcessInfo.processInfo.environment["REBORN_ZUNE_DEBUG_MINI_PLAYER_FIXTURE"] == "1",
           let template = tracks.first {
            let track = Music(
                id: template.id,
                url: ProcessInfo.processInfo.environment["REBORN_ZUNE_DEBUG_MINI_PLAYER_AUDIO_URL"]
                    .map(URL.init(fileURLWithPath:)) ?? template.url,
                title: "An Exceptionally Long Mini Player Track Title That Must Truncate at the Tail",
                artist: "A Very Long Artist Name for Mini Player Verification",
                albumArtist: template.albumArtist, albumTitle: template.albumTitle,
                year: template.year, duration: 3_661, artworkData: template.artworkData)
            engine.setQueue([track] + tracks.dropFirst())
            engine.seek(to: 0)
            return
        }
        engine.setQueue(tracks)
        engine.seek(to: max(0, engine.duration - 230))
    }

    private func showDebugUndoToastIfNeeded() {
        guard ProcessInfo.processInfo.environment["REBORN_ZUNE_DEBUG_TOAST"] == "undo" else { return }
        let store = PlaylistStore(modelContext: modelContext)
        do {
            let playlist = try store.createPlaylist(named: "undo sample")
            let snapshot = try store.deletePlaylist(playlist)
            playlistInteraction.showUndoableFeedback("Deleted \(snapshot.name)") {
                do { try store.restorePlaylist(snapshot) }
                catch { print("Screenshot undo failed: \(error)") }
            }
        } catch {
            print("Screenshot undo fixture failed: \(error)")
        }
    }
    #endif

    private func updateScreenSize() {
        if let screen = NSApp.windows.first?.screen ?? NSScreen.main {
            screenSize = screen.frame.size
        }
    }

    /// DEBUG-only harness hook: `REBORN_ZUNE_DEBUG_WINDOW_SIZE=WxH`
    /// forces the whole window frame so the resize sweep can run without
    /// Accessibility permissions, even over a restored frame. Production
    /// retains the user's saved window.
    private static var initialWindowTarget: CGSize? {
        #if DEBUG
        if let raw = ProcessInfo.processInfo.environment["REBORN_ZUNE_DEBUG_WINDOW_SIZE"] {
            let parts = raw.lowercased().split(separator: "x")
            if parts.count == 2,
               let w = Double(parts[0]), let h = Double(parts[1]),
               w > 0, h > 0 {
                return CGSize(width: w, height: h)
            }
        }
        #endif
        return nil
    }
}

/// M16.1: macOS 26+ can still paint a bright titlebar strip even with
/// `.windowStyle(.hiddenTitleBar)` — force full immersion: hidden title,
// M16.8 note: the M16.3 `WindowOriginReporter` (window-position @State →
// tile-wall counter-offset) was removed — `ScreenAnchorContainer` now
// repositions the wall at the AppKit/Core Animation level instead, so
// window drags no longer touch the SwiftUI update loop at all.
/// transparent titlebar, content extending through the titlebar region,
/// and drag-anywhere-to-move since there is no visible chrome to grab.
private struct WindowChromeConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { Self.apply(to: view) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        Self.apply(to: nsView)
    }

    private static func apply(to view: NSView) {
        guard let window = view.window else { return }
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.styleMask.insert(.fullSizeContentView)
        window.minSize = ResonantWindowGeometry.minimumFrameSize
        // M17.2: no background dragging — it forced the legacy AppKit
        // drag path (main thread per mouse event, ~20 effective fps)
        // and drag-anywhere was the wrong UX anyway. The invisible
        // titlebar strip still drags (WindowServer session); the tile
        // wall drags via AnchorNSView's performDrag (M17.2).
        window.isMovableByWindowBackground = false
        // M17.2: the UI paints every pixel (no materials/vibrancy
        // anywhere), so the window may be opaque. This is a ~2x window-
        // move throughput win (measured 27% → 64% of 60 Hz slots with
        // visible motion): a non-opaque window forces WindowServer to
        // re-blend it against the desktop on EVERY frame of a drag,
        // while an opaque one can be blitted. The window and every page
        // share the semantic paper color so uncovered slivers do not flash.
        window.isOpaque = true
        window.backgroundColor = ResonantColorTokens.paper.nsColor
    }
}

/// Bridges to the NSWindow once the view is installed, then applies the
/// DEBUG target frame size. The second, delayed pass corrects any later
/// SwiftUI sizing that would otherwise override the first.
private struct WindowSizeAccessor: NSViewRepresentable {
    let targetSize: CGSize?

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        apply(to: view, delays: [0, 0.4])
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private func apply(to view: NSView, delays: [TimeInterval]) {
        guard let targetSize else { return }
        for delay in delays {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                guard let window = view.window else { return }
                let clamped = ResonantWindowGeometry.clampedFrameSize(targetSize)
                let frame = NSRect(
                    x: window.frame.minX,
                    y: window.frame.maxY - clamped.height,
                    width: clamped.width,
                    height: clamped.height
                )
                window.setFrame(frame, display: true)
            }
        }
    }
}
