import AppKit
import SwiftData
import SwiftUI
import XCTest
@testable import RebornZuneCore

@MainActor
final class ResonantButtonKeyboardTests: XCTestCase {
    private var window: NSWindow?
    private var unexpectedMenu = false
    private var originalMenuPopupImplementation: IMP?
    private var replacementMenuPopupImplementation: IMP?

    override func tearDown() async throws {
        window?.orderOut(nil)
        window?.contentViewController = nil
        window = nil
    }

    func testFocusedButtonActivatesOnceOnSpace() {
        var activationCount = 0
        host(ResonantButton("Play album", variant: .primary) { activationCount += 1 })
        focusButton()

        sendKey(keyCode: 49, characters: " ")

        XCTAssertEqual(activationCount, 1)
    }

    func testFocusedButtonActivatesOnceOnReturn() {
        var activationCount = 0
        host(ResonantButton("Play album", variant: .primary) { activationCount += 1 })
        focusButton()

        sendKey(keyCode: 36, characters: "\r")

        XCTAssertEqual(activationCount, 1)
    }

    func testFocusedHeroButtonActivatesOnceOnSpaceAndReturn() {
        var activationCount = 0
        host(ResonantHeroButton(title: "Play album", primary: true, height: 44) {
            activationCount += 1
        })
        focusButton()

        sendKey(keyCode: 49, characters: " ")
        XCTAssertEqual(activationCount, 1)
        sendKey(keyCode: 36, characters: "\r")
        XCTAssertEqual(activationCount, 2)
    }

    func testFocusedBackLinkActivatesOnceOnSpaceAndReturn() {
        var activationCount = 0
        host(ResonantBackLink(destination: "Albums") { activationCount += 1 })
        focusButton()

        sendKey(keyCode: 49, characters: " ")
        XCTAssertEqual(activationCount, 1)
        sendKey(keyCode: 36, characters: "\r")
        XCTAssertEqual(activationCount, 2)
    }

    func testFocusedPivotActivatesOnceOnSpaceAndReturn() {
        let router = ResonantRouter(initial: .albums)
        host(PivotButton(pivot: .home, router: router))
        focusButton()

        sendKey(keyCode: 49, characters: " ")
        XCTAssertEqual(router.route, .home)
        router.go(.albums)
        sendKey(keyCode: 36, characters: "\r")
        XCTAssertEqual(router.route, .home)
    }

    func testFocusedAlbumCardActivatesOnceOnSpaceAndReturn() {
        var activationCount = 0
        let album = Album(id: "album", title: "Album", albumArtist: "Artist", year: nil, tracks: [])
        host(AlbumTile(album: album, onClick: { activationCount += 1 }, onPlay: {}))
        focusButton()

        sendKey(keyCode: 49, characters: " ")
        XCTAssertEqual(activationCount, 1)
        sendKey(keyCode: 36, characters: "\r")
        XCTAssertEqual(activationCount, 2)
    }

    func testFocusedTrackRowIgnoresSpaceAndActivatesOnceOnReturn() {
        var activationCount = 0
        let track = Music(
            id: "track", url: URL(fileURLWithPath: "/tmp/track.m4a"), title: "Track",
            artist: "Artist", albumArtist: "Artist", albumTitle: "Album", year: nil,
            duration: 60, artworkData: nil
        )
        var titleFocused = false
        var optionsFocused = false
        host(ResonantTrackRow(
            variant: .playlist, track: track, onPlay: { activationCount += 1 },
            onOptionsFocusChange: { optionsFocused = $0 },
            onRowFocusChange: { titleFocused = $0 }))
        for _ in 0..<4 where !titleFocused { focusButton() }
        guard titleFocused else {
            XCTFail("Could not focus the track title; optionsFocused=\(optionsFocused)")
            return
        }
        unexpectedMenu = false
        guard installMenuCancellationGuard() else { return }
        defer { restoreMenuPopup() }

        sendKeyAndWaitForMainQueue(keyCode: 49, characters: " ")
        XCTAssertFalse(unexpectedMenu, "Space on the title must not open the options menu")
        XCTAssertEqual(activationCount, 0)
        sendKeyAndWaitForMainQueue(keyCode: 36, characters: "\r")
        XCTAssertEqual(activationCount, 1)
        XCTAssertFalse(unexpectedMenu, "Return on the title must not open the options menu")
    }

    func testFocusedAlbumTrackReturnPlaysOnce() {
        var activationCount = 0
        let track = Music(
            id: "album-track", url: URL(fileURLWithPath: "/tmp/album-track.m4a"), title: "Track",
            artist: "Artist", albumArtist: "Artist", albumTitle: "Album", year: nil,
            duration: 60, artworkData: nil)
        var titleFocused = false
        host(ResonantTrackRow(
            variant: .album, track: track, onPlay: { activationCount += 1 },
            onRowFocusChange: { titleFocused = $0 }))
        for _ in 0..<4 where !titleFocused { focusButton() }
        guard titleFocused else {
            XCTFail("Could not focus the album track title")
            return
        }
        unexpectedMenu = false
        guard installMenuCancellationGuard() else { return }
        defer { restoreMenuPopup() }

        sendKeyAndWaitForMainQueue(keyCode: 36, characters: "\r")
        XCTAssertEqual(activationCount, 1)
        XCTAssertFalse(unexpectedMenu)
    }

    func testFocusedAlbumOptionsReturnOnlyOpensMenu() {
        var activationCount = 0
        var optionsFocused = false
        host(AlbumTextMenu(
            title: "options",
            accessibilityLabel: "Song options for Track",
            accessibilityID: "album-song-options-album-track",
            fontSize: 19,
            width: 84,
            height: 56,
            entries: [AlbumMenuEntry(title: "Play Now") { activationCount += 1 }],
            rowFocused: false,
            onFocusChange: { optionsFocused = $0 }
        ))
        focusButton()
        guard optionsFocused else {
            XCTFail("Could not focus the album song options")
            return
        }
        unexpectedMenu = false
        guard installMenuCancellationGuard() else { return }
        defer { restoreMenuPopup() }

        sendKeyAndWaitForMainQueue(keyCode: 36, characters: "\r")
        XCTAssertEqual(activationCount, 0)
        XCTAssertTrue(unexpectedMenu)
    }

    func testUpNextRemoveButtonActivatesOnceOnSpaceAndReturn() {
        var removalCount = 0
        let track = Music(
            id: "up-next-remove", url: URL(fileURLWithPath: "/tmp/up-next-remove.m4a"),
            title: "Up Next Remove", artist: "Artist", albumArtist: "Artist",
            albumTitle: "Album", year: nil, duration: 60, artworkData: nil
        )
        host(ResonantTrackRow(
            variant: .upNext,
            track: track,
            onRemove: { removalCount += 1 },
            revealsActions: true
        ))

        focusButton()
        sendKey(keyCode: 49, characters: " ")
        XCTAssertEqual(removalCount, 1)
        sendKey(keyCode: 36, characters: "\r")
        XCTAssertEqual(removalCount, 2)
    }

    func testFocusedArtistButtonActivatesOnceOnSpaceAndReturn() {
        var activationCount = 0
        host(
            ResonantArtistButton(name: "Artist", font: .body, tracking: 0, expands: false) {
                activationCount += 1
            }
            .frame(width: 200, height: 40)
        )
        focusButton()

        sendKey(keyCode: 49, characters: " ")
        XCTAssertEqual(activationCount, 1)
        sendKey(keyCode: 36, characters: "\r")
        XCTAssertEqual(activationCount, 2)
    }

    func testFocusedSettingsButtonActivatesOnceOnSpaceAndReturn() {
        var activationCount = 0
        host(PivotSettingsButton { activationCount += 1 })
        focusButton()

        sendKey(keyCode: 49, characters: " ")
        XCTAssertEqual(activationCount, 1)
        sendKey(keyCode: 36, characters: "\r")
        XCTAssertEqual(activationCount, 2)
    }

    func testButtonIgnoresKeyRepeatAndKeyUp() {
        var activationCount = 0
        host(ResonantButton("Play album", variant: .primary) { activationCount += 1 })
        focusButton()

        sendKey(keyCode: 49, characters: " ")
        sendKey(keyCode: 49, characters: " ", isARepeat: true)
        sendKey(keyCode: 49, characters: " ", isARepeat: true)
        sendKey(keyCode: 49, characters: " ", type: .keyUp)
        sendKey(keyCode: 36, characters: "\r", isARepeat: true)
        sendKey(keyCode: 36, characters: "\r", type: .keyUp)

        XCTAssertEqual(activationCount, 1)
    }

    func testDisabledHeroButtonDoesNotActivateOnSpaceOrReturn() {
        var activationCount = 0
        host(
            ResonantHeroButton(title: "Play album", primary: true, height: 44) {
                activationCount += 1
            }
            .disabled(true)
        )
        focusButton()

        sendKey(keyCode: 49, characters: " ")
        sendKey(keyCode: 36, characters: "\r")

        XCTAssertEqual(activationCount, 0)
    }

    func testHeroButtonIgnoresKeyRepeatAndKeyUp() {
        var activationCount = 0
        host(ResonantHeroButton(title: "Play album", primary: true, height: 44) {
            activationCount += 1
        })
        focusButton()

        sendKey(keyCode: 49, characters: " ")
        sendKey(keyCode: 49, characters: " ", isARepeat: true)
        sendKey(keyCode: 49, characters: " ", type: .keyUp)
        sendKey(keyCode: 36, characters: "\r", isARepeat: true)
        sendKey(keyCode: 36, characters: "\r", type: .keyUp)

        XCTAssertEqual(activationCount, 1)
    }

    func testDisabledButtonDoesNotActivateOnSpaceOrReturn() {
        var activationCount = 0
        host(
            ResonantButton("Create", variant: .primary) { activationCount += 1 }
                .disabled(true)
        )
        focusButton()

        sendKey(keyCode: 49, characters: " ")
        sendKey(keyCode: 36, characters: "\r")

        XCTAssertEqual(activationCount, 0)
    }

    func testFocusedDefaultActionButtonActivatesOnceOnReturn() {
        var activationCount = 0
        host(
            ResonantButton("Create", variant: .primary) { activationCount += 1 }
                .keyboardShortcut(.defaultAction)
        )
        focusButton()

        sendKey(keyCode: 36, characters: "\r")

        XCTAssertEqual(activationCount, 1)
    }

    func testScrubberTabPassesThroughOutsidePlaylistDetail() async {
        let routes: [ResonantRouter.Route] = [.albums, .artists, .search, .playlists]

        for route in routes {
            var requestCount = 0
            var forwardedTabCount = 0
            let engine = makeSeekableEngine()
            host(
                MiniPlayer(
                    engine: engine,
                    spacing: ResonantSpacing.for(.cozy),
                    onOpenNowPlaying: {}
                )
                .environment(
                    \.resonantScrubberTabAction,
                    MiniPlayerTabPolicy.action(for: route) { requestCount += 1 }
                )
            )
            await focusScrubber(engine: engine)
            let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                if event.keyCode == 48 { forwardedTabCount += 1 }
                return event
            }

            sendKey(keyCode: 48, characters: "\t")
            if let monitor { NSEvent.removeMonitor(monitor) }

            XCTAssertEqual(requestCount, 0, "Tab must not request Playlist focus on \(route)")
            XCTAssertEqual(forwardedTabCount, 1, "Tab must pass through on \(route)")
        }
    }

    func testScrubberTabUsesPlaylistFocusAction() async {
        var requestCount = 0
        let engine = makeSeekableEngine()
        host(
            MiniPlayer(
                engine: engine,
                spacing: ResonantSpacing.for(.cozy),
                onOpenNowPlaying: {}
            )
            .environment(
                \.resonantScrubberTabAction,
                MiniPlayerTabPolicy.action(for: .playlist("playlist")) { requestCount += 1 }
            )
        )
        await focusScrubber(engine: engine)
        XCTAssertEqual(requestCount, 0, "Focus setup must not hand off before the final Tab")

        sendKey(keyCode: 48, characters: "\t")

        XCTAssertEqual(requestCount, 1)
    }

    func testDisabledScrubberCannotSeekOrInterceptTab() {
        let emptyEngine = PlaybackEngine()
        let unknownDurationEngine = PlaybackEngine()
        unknownDurationEngine.setQueue([Music(
            id: "unknown-duration", url: URL(fileURLWithPath: "/tmp/unknown-duration.m4a"),
            title: "Unknown Duration", artist: "Artist", albumArtist: "Artist",
            albumTitle: "Album", year: nil, duration: 0, artworkData: nil
        )])

        for engine in [emptyEngine, unknownDurationEngine] {
            var requestCount = 0
            var forwardedTabCount = 0
            var signals: [PlaybackSignal] = []
            engine.playbackSignalHandler = { signals.append($0) }
            host(
                MiniPlayer(engine: engine, spacing: ResonantSpacing.for(.cozy), onOpenNowPlaying: {})
                    .environment(
                        \.resonantScrubberTabAction,
                        MiniPlayerTabPolicy.action(for: .playlist("playlist")) { requestCount += 1 }
                    )
            )
            let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                if event.keyCode == 48 { forwardedTabCount += 1 }
                return event
            }

            sendKey(keyCode: 124, characters: "\u{2192}")
            XCTAssertEqual(engine.currentTime, 0)
            XCTAssertTrue(signals.filter { if case .seek = $0 { true } else { false } }.isEmpty)
            if let window, let input = findScrubberInput(in: window.contentView!) {
                let point = input.convert(CGPoint(x: input.bounds.midX, y: input.bounds.midY), to: input.superview)
                XCTAssertNil(input.hitTest(point), "Disabled duration must remove the real pointer event route")
            } else {
                XCTFail("Missing scrubber input view")
            }
            sendKey(keyCode: 48, characters: "\t")
            if let monitor { NSEvent.removeMonitor(monitor) }

            XCTAssertEqual(requestCount, 0)
            XCTAssertEqual(forwardedTabCount, 1)
        }
    }

    func testKnownDurationArrowRoutesExactlyOneSeek() async {
        let engine = makeSeekableEngine()
        var signals: [PlaybackSignal] = []
        engine.playbackSignalHandler = { signals.append($0) }
        host(MiniPlayer(engine: engine, spacing: ResonantSpacing.for(.cozy), onOpenNowPlaying: {}))
        await focusScrubber(engine: engine)
        let initialSeekCount = signals.filter { if case .seek = $0 { true } else { false } }.count

        sendKey(keyCode: 124, characters: "\u{2192}")
        await Task.yield()
        await Task.yield()

        XCTAssertEqual(engine.currentTime, 10)
        XCTAssertEqual(
            signals.filter { if case .seek = $0 { true } else { false } }.count,
            initialSeekCount + 1,
            "One arrow event must take one shared keyboard seek path")
        if let window, let input = findScrubberInput(in: window.contentView!) {
            let point = input.convert(CGPoint(x: input.bounds.midX, y: input.bounds.midY), to: input.superview)
            XCTAssertNotNil(input.hitTest(point), "Known duration must keep the real pointer event route enabled")
        } else {
            XCTFail("Missing scrubber input view")
        }
    }

    func testKeyboardSeekReplacesPointerPreviewWithCurrentTime() async throws {
        let engine = makeSeekableEngine()
        host(MiniPlayer(engine: engine, spacing: ResonantSpacing.for(.cozy), onOpenNowPlaying: {}))
        await focusScrubber(engine: engine)
        let before = try XCTUnwrap(scrubberTooltipBitmap())

        sendKey(keyCode: 124, characters: "\u{2192}")
        for _ in 0..<20 {
            if engine.currentTime == 10 { break }
            await Task.yield()
        }
        let after = try XCTUnwrap(scrubberTooltipBitmap())

        XCTAssertEqual(engine.currentTime, 10)
        XCTAssertNotEqual(before, after)
    }

    func testGlobalSkipsReplacePointerPreviewInBothDirections() async throws {
        let engine = makeSeekableEngine()
        host(MiniPlayer(engine: engine, spacing: ResonantSpacing.for(.cozy), onOpenNowPlaying: {}))
        let contentView = try XCTUnwrap(window?.contentView)
        let input = try XCTUnwrap(findScrubberInput(in: contentView))
        try moveScrubberPointer(to: input.bounds.midX)
        try dragScrubber(from: input.bounds.midX, to: -20)
        let hover = try XCTUnwrap(scrubberTooltipBitmap())

        engine.skipForward()
        engine.skipForward()
        var afterForward = hover
        for _ in 0..<20 {
            afterForward = try XCTUnwrap(scrubberTooltipBitmap())
            if engine.currentTime == 30, afterForward != hover { break }
            await Task.yield()
        }
        XCTAssertEqual(engine.currentTime, 30)
        XCTAssertNotEqual(hover, afterForward)

        let thirtySecondX = input.bounds.width * 30 / 252
        try moveScrubberPointer(to: input.bounds.midX)
        try dragScrubber(from: input.bounds.midX, to: thirtySecondX)
        let backwardHover = try XCTUnwrap(scrubberTooltipBitmap())

        engine.skipBackward()
        engine.skipBackward()
        var afterBackward = backwardHover
        for _ in 0..<20 {
            afterBackward = try XCTUnwrap(scrubberTooltipBitmap())
            if engine.currentTime == 0, afterBackward != backwardHover { break }
            await Task.yield()
        }
        XCTAssertEqual(engine.currentTime, 0)
        XCTAssertNotEqual(backwardHover, afterBackward)
    }

    func testPlaybackClockKeepsPointerPreview() async throws {
        let player = KeyboardQueuePlayer()
        let engine = makeSeekableEngine(player: player)
        host(MiniPlayer(engine: engine, spacing: ResonantSpacing.for(.cozy), onOpenNowPlaying: {}))
        let contentView = try XCTUnwrap(window?.contentView)
        let input = try XCTUnwrap(findScrubberInput(in: contentView))
        try moveScrubberPointer(to: input.bounds.midX)
        try dragScrubber(from: input.bounds.midX, to: input.bounds.width * 30 / 252)
        let currentTimePreview = try XCTUnwrap(scrubberTooltipBitmap())

        try moveScrubberPointer(to: input.bounds.midX)
        var pointerPreview = currentTimePreview
        for _ in 0..<20 {
            pointerPreview = try XCTUnwrap(scrubberTooltipBitmap())
            if pointerPreview != currentTimePreview { break }
            await Task.yield()
        }
        XCTAssertNotEqual(currentTimePreview, pointerPreview)
        let revision = engine.seekRevision

        player.onTimeUpdate?(10, nil)
        for _ in 0..<20 {
            if engine.currentTime == 10 { break }
            await Task.yield()
        }
        let afterClockUpdate = try XCTUnwrap(scrubberTooltipBitmap())

        XCTAssertEqual(engine.currentTime, 10)
        XCTAssertEqual(engine.seekRevision, revision)
        XCTAssertEqual(pointerPreview, afterClockUpdate)
    }

    func testScrubberResizeInvalidatesPointerPreviewUntilPointerMoves() async throws {
        host(
            ResonantScrubber(
                currentTime: 30,
                duration: 240,
                draggedTime: .constant(nil),
                onSeek: { _ in }
            )
            .frame(maxWidth: .infinity)
            .frame(height: ResonantScrubber.hitTargetHeight),
            size: CGSize(width: 200, height: 120)
        )
        let resting = try XCTUnwrap(scrubberTooltipBitmap())
        try moveScrubberPointer(to: 0)
        var before = resting
        for _ in 0..<20 {
            before = try XCTUnwrap(scrubberTooltipBitmap())
            if before != resting { break }
            await Task.yield()
        }
        XCTAssertNotEqual(resting, before, "Pointer entry must produce a visible hover preview")

        try await resizeScrubber(to: 100)
        var afterResize = before
        for _ in 0..<20 {
            afterResize = try XCTUnwrap(scrubberTooltipBitmap())
            if afterResize != before { break }
            await Task.yield()
        }
        XCTAssertNotEqual(before, afterResize)

        try moveScrubberPointer(to: 50)
        var afterPointerMove = afterResize
        for _ in 0..<20 {
            afterPointerMove = try XCTUnwrap(scrubberTooltipBitmap())
            if afterPointerMove != afterResize { break }
            await Task.yield()
        }
        XCTAssertNotEqual(afterResize, afterPointerMove)
    }

    func testEnteringPlaylistDoesNotAutoFocusPlayList() async throws {
        let fixture = try makePlaylistDetail()
        host(
            PlaylistScreen(
                playlist: fixture.playlist,
                library: fixture.library,
                spacing: ResonantSpacing.for(.cozy),
                engine: fixture.engine
            )
            .modelContainer(fixture.container)
            .environment(\.resonantWindowSize, CGSize(width: 1200, height: 800)),
            size: CGSize(width: 1200, height: 800)
        )
        await Task.yield()
        await Task.yield()

        sendKey(keyCode: 49, characters: " ")

        XCTAssertNil(fixture.engine.currentItem, "Space must not activate an unfocused playlist")
    }

    func testPlaylistNameFieldReturnSubmitsOnce() {
        var submittedNames: [String] = []
        host(MacPlaylistNameSheet(
            title: "CREATE PLAYLIST",
            confirmation: "Create",
            initialName: "Keyboard",
            onCancel: {},
            onConfirm: { submittedNames.append($0) }
        ))

        func editableTextField(in view: NSView) -> NSTextField? {
            if let field = view as? NSTextField, field.isEditable { return field }
            for subview in view.subviews {
                if let field = editableTextField(in: subview) { return field }
            }
            return nil
        }
        guard let window, let contentView = window.contentView,
              let field = editableTextField(in: contentView) else {
            return XCTFail("Could not find the playlist name text field")
        }
        guard window.makeFirstResponder(field) else {
            return XCTFail("Could not focus the playlist name text field")
        }
        guard let editor = field.currentEditor() else {
            return XCTFail("The playlist name field must have an editor")
        }
        guard editor === window.firstResponder else {
            return XCTFail("The playlist name field editor must be first responder")
        }

        sendKey(keyCode: 36, characters: "\r")

        XCTAssertEqual(submittedNames, ["Keyboard"])
    }

    func testAlbumSquareButtonActivatesOnceOnSpaceAndReturn() {
        var activationCount = 0
        host(AlbumSquareButton(
            systemName: "plus",
            label: "Add album to playlist",
            accessibilityID: "album-add-to-playlist-button",
            size: 44,
            action: { activationCount += 1 }
        ))
        focusButton()

        sendKey(keyCode: 49, characters: " ")
        XCTAssertEqual(activationCount, 1)
        sendKey(keyCode: 36, characters: "\r")
        XCTAssertEqual(activationCount, 2)
    }

    private func makePlaylistDetail() throws -> (
        container: ModelContainer,
        playlist: StoredPlaylist,
        library: ResonantLibrary,
        engine: PlaybackEngine,
        tracks: [Music]
    ) {
        let tracks = (1...2).map { index in
            Music(
                id: "track-\(index)", url: URL(fileURLWithPath: "/tmp/track-\(index).m4a"),
                title: "Track \(index)", artist: "Artist", albumArtist: "Artist",
                albumTitle: "Album", year: nil, duration: 60, artworkData: nil
            )
        }
        let container = try RebornZunePersistence.makeInMemoryContainer()
        let context = ModelContext(container)
        let playlist = StoredPlaylist(name: "Keyboard")
        context.insert(playlist)
        for (index, track) in tracks.enumerated() {
            context.insert(StoredPlaylistEntry(
                orderIndex: index, musicID: track.id, playlist: playlist))
        }
        try context.save()
        return (container, playlist, ResonantLibrary.from(tracks: tracks), PlaybackEngine(), tracks)
    }

    private func host<Content: View>(_ content: Content, size: CGSize = CGSize(width: 560, height: 240)) {
        let controller = NSHostingController(rootView: content)
        controller.sizingOptions = []
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = controller
        controller.view.frame = NSRect(origin: .zero, size: size)
        window.orderFrontRegardless()
        window.makeKey()
        window.makeMain()
        window.makeFirstResponder(controller.view)
        controller.view.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date())
        self.window = window
    }

    private final class KeyboardQueuePlayer: QueuePlayer {
        var volume: Double = 1
        var currentTime: TimeInterval = 0
        var onTimeUpdate: ((TimeInterval, TimeInterval?) -> Void)?
        var onPlaybackStatusChange: ((QueuePlaybackStatus) -> Void)?
        var onItemEnd: (() -> Void)?
        func replaceItems(with urls: [URL]) {}
        func play() {}
        func pause() {}
        func seek(to seconds: TimeInterval) {}
        func invalidate() {}
    }

    private func makeSeekableEngine(player providedPlayer: KeyboardQueuePlayer? = nil) -> PlaybackEngine {
        let player = providedPlayer ?? KeyboardQueuePlayer()
        let engine = PlaybackEngine(playerFactory: { player }, timeSource: { 0 })
        engine.setQueue([Music(
            id: "seekable", url: URL(fileURLWithPath: "/tmp/seekable.m4a"),
            title: "Seekable", artist: "Artist", albumArtist: "Artist",
            albumTitle: "Album", year: nil, duration: 252, artworkData: nil
        )])
        XCTAssertEqual(engine.duration, 252)
        return engine
    }

    private func focusScrubber(engine: PlaybackEngine) async {
        guard let window, let contentView = window.contentView,
              let input = findScrubberInput(in: contentView) else {
            XCTFail("Missing scrubber input view")
            return
        }
        let location = input.convert(CGPoint(x: input.bounds.minX, y: input.bounds.midY), to: nil)
        guard let mouseDown = NSEvent.mouseEvent(
            with: .leftMouseDown, location: location, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1),
              let mouseUp = NSEvent.mouseEvent(
            with: .leftMouseUp, location: location, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, eventNumber: 1, clickCount: 1, pressure: 0) else {
            XCTFail("Could not create scrubber click events")
            return
        }
        NSApp.postEvent(mouseUp, atStart: false)
        input.mouseDown(with: mouseDown)
        sendKey(keyCode: 124, characters: "\u{2192}")
        for _ in 0..<20 {
            if engine.currentTime == 5 { return }
            await Task.yield()
        }
        XCTFail("A scrubber start click followed by one arrow did not seek exactly once to five seconds; time=\(engine.currentTime), responder=\(String(describing: window.firstResponder))")
    }

    private func dragScrubber(from startX: CGFloat, to endX: CGFloat) throws {
        guard let window, let contentView = window.contentView,
              let input = findScrubberInput(in: contentView) else {
            XCTFail("Missing scrubber input view")
            return
        }
        func event(
            _ type: NSEvent.EventType, x: CGFloat, number: Int, pressure: Float
        ) throws -> NSEvent {
            let location = input.convert(CGPoint(x: x, y: input.bounds.midY), to: nil)
            return try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: location, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil,
                eventNumber: number, clickCount: 1, pressure: pressure))
        }
        let mouseDown = try event(.leftMouseDown, x: startX, number: 0, pressure: 1)
        let dragged = try event(.leftMouseDragged, x: endX, number: 1, pressure: 1)
        let mouseUp = try event(.leftMouseUp, x: endX, number: 2, pressure: 0)
        NSApp.postEvent(dragged, atStart: false)
        NSApp.postEvent(mouseUp, atStart: false)
        input.mouseDown(with: mouseDown)
        RunLoop.current.run(until: Date())
    }

    private func moveScrubberPointer(to x: CGFloat) throws {
        guard let window, let contentView = window.contentView,
              let input = findScrubberInput(in: contentView) else {
            XCTFail("Missing scrubber input view")
            return
        }
        let location = input.convert(CGPoint(x: x, y: input.bounds.midY), to: nil)
        let event = try XCTUnwrap(NSEvent.mouseEvent(
            with: .mouseMoved, location: location, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, clickCount: 0, pressure: 0))
        input.mouseMoved(with: event)
        RunLoop.current.run(until: Date())
    }

    private func resizeScrubber(to width: CGFloat) async throws {
        let contentView = try XCTUnwrap(window?.contentView)
        contentView.frame.size.width = width
        contentView.layoutSubtreeIfNeeded()
        for _ in 0..<20 {
            if let input = findScrubberInput(in: contentView), input.bounds.width == width {
                return
            }
            await Task.yield()
        }
        XCTFail("Scrubber did not resize to \(width) points")
    }

    private func scrubberTooltipBitmap() -> Data? {
        guard let contentView = window?.contentView,
              let input = findScrubberInput(in: contentView) else { return nil }
        contentView.layoutSubtreeIfNeeded()
        let inputFrame = input.convert(input.bounds, to: contentView)
        let tooltipRect = CGRect(
            x: inputFrame.minX + 28 - 32,
            y: inputFrame.minY - 18 - 16,
            width: 64,
            height: 32
        )
        guard let bitmap = contentView.bitmapImageRepForCachingDisplay(in: tooltipRect) else {
            return nil
        }
        contentView.cacheDisplay(in: tooltipRect, to: bitmap)
        return bitmap.representation(using: .png, properties: [:])
    }

    private func findScrubberInput(in view: NSView) -> NSView? {
        if view.accessibilityIdentifier() == "playback-scrubber-input" { return view }
        for subview in view.subviews {
            if let match = findScrubberInput(in: subview) { return match }
        }
        return nil
    }

    private func installMenuCancellationGuard() -> Bool {
        let selector = NSSelectorFromString(
            "popUpMenuPositioningItem:atLocation:inView:")
        guard let method = class_getInstanceMethod(NSMenu.self, selector) else {
            XCTFail("NSMenu popup interception is unavailable")
            return false
        }
        let replacement: @convention(block) (
            NSMenu, NSMenuItem?, CGPoint, NSView?
        ) -> Bool = { menu, _, _, _ in
            self.unexpectedMenu = true
            menu.cancelTracking()
            return false
        }
        let replacementImplementation = imp_implementationWithBlock(replacement)
        replacementMenuPopupImplementation = replacementImplementation
        originalMenuPopupImplementation = method_setImplementation(
            method, replacementImplementation)
        return true
    }

    private func restoreMenuPopup() {
        guard let originalMenuPopupImplementation else { return }
        let selector = NSSelectorFromString(
            "popUpMenuPositioningItem:atLocation:inView:")
        if let method = class_getInstanceMethod(NSMenu.self, selector) {
            method_setImplementation(method, originalMenuPopupImplementation)
        }
        self.originalMenuPopupImplementation = nil
        if let replacementMenuPopupImplementation {
            imp_removeBlock(replacementMenuPopupImplementation)
        }
        self.replacementMenuPopupImplementation = nil
    }

    private func sendKeyAndWaitForMainQueue(keyCode: UInt16, characters: String) {
        sendKey(keyCode: keyCode, characters: characters)
        let processed = expectation(description: "Main queue processed key event")
        DispatchQueue.main.async { processed.fulfill() }
        XCTAssertEqual(XCTWaiter.wait(for: [processed], timeout: 1), .completed)
    }

    private func focusButton() {
        sendKey(keyCode: 48, characters: "\t")
    }

    private func sendKey(
        keyCode: UInt16,
        characters: String,
        type: NSEvent.EventType = .keyDown,
        isARepeat: Bool = false,
        modifiers: NSEvent.ModifierFlags = []
    ) {
        guard let event = NSEvent.keyEvent(
            with: type,
            location: .zero,
            modifierFlags: modifiers,
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window?.windowNumber ?? 0,
            context: nil,
            characters: characters,
            charactersIgnoringModifiers: characters,
            isARepeat: isARepeat,
            keyCode: keyCode
        ) else {
            return XCTFail("Could not create key event")
        }
        NSApp.sendEvent(event)
        RunLoop.current.run(until: Date())
    }
}
