import SwiftUI
import RebornZuneCore
import SwiftData

@main
struct RebornZuneMacApp: App {
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var appDelegate
    @State private var router = ResonantRouter(initial: ResonantRouter.envInitialRoute())
    @State private var playlistInteraction = PlaylistInteractionState()

    /// Persistent SwiftData container holding playlists + app settings.
    /// Failure to open falls back to an in-memory container so the app
    /// can still launch (the user just loses persistence).
    private let modelContainer = RebornZuneMacApp.sharedContainer
    private let queueStore: QueueStore
    @State private var engine: PlaybackEngine
    @State private var library: LibraryCoordinator
    @State private var history: PlayHistory

    init() {
        queueStore = QueueStore(container: RebornZuneMacApp.sharedContainer)
        let root: URL
        if let override = ProcessInfo.processInfo.environment["REBORN_ZUNE_DEBUG_LIBRARY_FOLDER"] {
            root = URL(fileURLWithPath: override)
        } else {
            root = FileManager.default.urls(for: .musicDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Music")
        }
        let library = LibraryCoordinator(
            container: RebornZuneMacApp.sharedContainer,
            sources: [FolderFileSource(root: root)])
        _library = State(initialValue: library)
        let history = PlayHistory(container: RebornZuneMacApp.sharedContainer)
        _history = State(initialValue: history)
        let engine = PlaybackEngine(fileAccess: { [weak library] url in
            if ResonantDemoLibrary.allowsDirectPlayback(of: url) {
                return try NoLibraryBookmarkAccess().startAccessing(bookmark: Data(), at: url)
            }
            guard let library else { throw LibraryBookmarkError.accessDenied(url.path) }
            return try library.startPlaybackAccess(for: url)
        })
        engine.playbackSignalHandler = { [weak history] signal in
            try? history?.record(signal)
        }
        _engine = State(initialValue: engine)
        #if DEBUG
        seedDebugPlaylistFixtureIfNeeded()
        #endif
    }

    #if DEBUG
    private func seedDebugPlaylistFixtureIfNeeded() {
        guard ProcessInfo.processInfo.environment["REBORN_ZUNE_DEBUG_PLAYLIST_FIXTURE"] == "1" else { return }
        let context = ModelContext(modelContainer)
        let store = PlaylistStore(modelContext: context)
        do {
            if try context.fetch(FetchDescriptor<StoredPlaylist>()).isEmpty {
                if ProcessInfo.processInfo.environment["REBORN_ZUNE_DEBUG_NAVIGATION_FIXTURE"] == "1" {
                    let playlist = try store.createPlaylist(named: "夜航电台")
                    let trackIDs = (1...11).map { "a01-\(String(format: "%02d", $0))" } + ["a02-01"]
                    try store.addTracks(trackIDs, to: playlist)
                    return
                }
                for count in 0...4 {
                    let playlist = try store.createPlaylist(named: ["empty", "one cover", "two covers", "three covers", "four covers"][count])
                    if count > 0 {
                        try store.addTracks((1...count).map { "a0\($0)-01" }, to: playlist)
                    }
                }
            }
        } catch {
            print("Screenshot playlist fixture failed: \(error)")
        }
    }
    #endif

    /// One container shared by SwiftUI (`.modelContainer`) and the Library
    /// coordinator, so both see the same store. DEBUG builds honor
    /// `REBORN_ZUNE_DEBUG_STORE=<path>` to isolate verification runs.
    static let sharedContainer: ModelContainer = {
        do {
            #if DEBUG
            if let path = ProcessInfo.processInfo.environment["REBORN_ZUNE_DEBUG_STORE"] {
                return try RebornZunePersistence.makePersistentContainer(at: URL(fileURLWithPath: path))
            }
            #endif
            return try RebornZunePersistence.makePersistentContainer()
        } catch {
            return (try? RebornZunePersistence.makeInMemoryContainer())
                ?? (try! ModelContainer(for: RebornZunePersistence.schema,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true)))
        }
    }()

    /// Initial window target size. 1440 × 900 (the Resonant design
    /// canvas, scale 1.0) by default. DEBUG builds honor
    /// `REBORN_ZUNE_DEBUG_WINDOW_SIZE=WxH` so the screenshot harness
    /// can drive the resize sweep without Accessibility permissions.
    private static var initialWindowSize: CGSize {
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
        return CGSize(width: 1440, height: 900)
    }

    var body: some Scene {
        WindowGroup {
            ContentView(library: library, engine: engine, history: history,
                        router: router, playlistInteraction: playlistInteraction,
                        appDelegate: appDelegate, queueStore: queueStore)
                .frame(minWidth: 1, minHeight: 1)
        }
        .windowResizability(.contentMinSize)
        // First-launch window size (later launches restore the user's
        // frame). `idealWidth/idealHeight` on the content frame is NOT
        // honored by WindowGroup initial sizing — the window falls back
        // to the content minimum — so the default must be set here.
        .defaultSize(width: Self.initialWindowSize.width,
                     height: Self.initialWindowSize.height)
        .modelContainer(modelContainer)
        // Resonant v2 sketch: chrome="off". Hide the system titlebar so
        // the canvas extends to the top of the window; native traffic
        // lights stay (functional necessity) and float over content.
        .windowStyle(.hiddenTitleBar)
        .commands {
            MacSystemCommands(
                engine: engine,
                router: router,
                playlistInteraction: playlistInteraction,
                onUndo: {
                    if !playlistInteraction.performUndo() {
                        NSApp.keyWindow?.undoManager?.undo()
                    }
                }
            )
        }

        Settings {
            LibrarySourcesSettingsView(library: library)
        }
    }
}
