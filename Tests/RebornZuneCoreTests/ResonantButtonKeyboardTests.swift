import AppKit
import ApplicationServices
import SwiftData
import SwiftUI
import XCTest
@testable import RebornZuneCore

@MainActor
final class ResonantButtonKeyboardTests: XCTestCase {
    private var window: NSWindow?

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
        host(ResonantTrackRow(variant: .playlist, track: track, onPlay: { activationCount += 1 }))
        focusButton()

        sendKey(keyCode: 49, characters: " ")
        XCTAssertEqual(activationCount, 0)
        sendKey(keyCode: 36, characters: "\r")
        XCTAssertEqual(activationCount, 1)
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

    func testPlaylistTabMonitorHandlesFocusedForwardTab() {
        var requestCount = 0
        host(
            Text("Playlist")
                .background(PlaylistTabMonitor(focus: .play) { backward in
                    XCTAssertFalse(backward)
                    requestCount += 1
                    return true
                })
        )

        sendKey(keyCode: 48, characters: "\t")

        XCTAssertEqual(requestCount, 1)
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

    private func makeSeekableEngine() -> PlaybackEngine {
        let player = KeyboardQueuePlayer()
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
        for tabCount in 0...12 {
            if focusedScrubberDescription() != nil {
                sendKey(keyCode: 124, characters: "\u{2192}")
                for _ in 0..<20 {
                    if engine.currentTime == 5 { return }
                    await Task.yield()
                }
                XCTFail("Focused scrubber did not seek exactly once to five seconds; time=\(engine.currentTime), \(focusedElementDiagnostics())")
                return
            }
            guard tabCount < 12 else { break }
            sendKey(keyCode: 48, characters: "\t")
            for _ in 0..<20 {
                await Task.yield()
                if focusedScrubberDescription() != nil { break }
            }
        }
        XCTFail("Could not explicitly focus playback scrubber after 12 Tabs; \(focusedElementDiagnostics())")
    }

    private func focusedScrubberDescription() -> String? {
        if let description = locallyFocusedScrubberDescription() {
            return description
        }
        let application = AXUIElementCreateApplication(NSRunningApplication.current.processIdentifier)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            application, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused else { return nil }
        let element = focused as! AXUIElement
        var identifier: CFTypeRef?
        if AXUIElementCopyAttributeValue(
            element, kAXIdentifierAttribute as CFString, &identifier) == .success,
           identifier as? String == "playback-scrubber" {
            return "playback-scrubber"
        }
        var description: CFTypeRef?
        if AXUIElementCopyAttributeValue(
            element, kAXDescriptionAttribute as CFString, &description) == .success,
           let text = description as? String, text.hasPrefix("Playback position") {
            return text
        }
        return nil
    }

    private func locallyFocusedScrubberDescription() -> String? {
        let directElements = [
            NSApp.accessibilityApplicationFocusedUIElement,
            window?.accessibilityFocusedUIElement,
            window?.contentView?.accessibilityFocusedUIElement
        ]
        for case let element as NSAccessibilityProtocol in directElements {
            if let description = scrubberDescription(for: element) {
                return description
            }
        }
        guard let window else { return nil }
        var visited = Set<ObjectIdentifier>()
        var remainingNodes = 512
        return focusedScrubber(in: window, visited: &visited, remainingNodes: &remainingNodes)
    }

    private func focusedScrubber(
        in element: NSAccessibilityProtocol,
        visited: inout Set<ObjectIdentifier>,
        remainingNodes: inout Int
    ) -> String? {
        guard remainingNodes > 0 else { return nil }
        let identity = ObjectIdentifier(element as AnyObject)
        guard visited.insert(identity).inserted else { return nil }
        remainingNodes -= 1
        if element.isAccessibilityFocused(), let description = scrubberDescription(for: element) {
            return description
        }
        for case let child as NSAccessibilityProtocol in element.accessibilityChildren() ?? [] {
            if let description = focusedScrubber(
                in: child, visited: &visited, remainingNodes: &remainingNodes) {
                return description
            }
        }
        return nil
    }

    private func scrubberDescription(for element: NSAccessibilityProtocol) -> String? {
        if element.accessibilityIdentifier() == "playback-scrubber" {
            return "playback-scrubber"
        }
        if let label = element.accessibilityLabel(), label.hasPrefix("Playback position") {
            return label
        }
        return nil
    }

    private func focusedElementDiagnostics() -> String {
        let local = (NSApp.accessibilityApplicationFocusedUIElement
            ?? window?.accessibilityFocusedUIElement
            ?? window?.contentView?.accessibilityFocusedUIElement) as? NSAccessibilityProtocol
        let localDescription = "local id=\(local?.accessibilityIdentifier() ?? "nil"), label=\(local?.accessibilityLabel() ?? "nil"), responder=\(String(describing: window?.firstResponder))"
        let application = AXUIElementCreateApplication(NSRunningApplication.current.processIdentifier)
        var focused: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(
            application, kAXFocusedUIElementAttribute as CFString, &focused)
        guard status == .success, let focused else {
            return "\(localDescription); AXFocusedUIElement status=\(status.rawValue)"
        }
        let element = focused as! AXUIElement
        var identifier: CFTypeRef?
        var description: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXIdentifierAttribute as CFString, &identifier)
        AXUIElementCopyAttributeValue(element, kAXDescriptionAttribute as CFString, &description)
        return "\(localDescription); AX id=\(identifier as? String ?? "nil"), description=\(description as? String ?? "nil")"
    }

    private func findScrubberInput(in view: NSView) -> NSView? {
        if view.accessibilityIdentifier() == "playback-scrubber-input" { return view }
        for subview in view.subviews {
            if let match = findScrubberInput(in: subview) { return match }
        }
        return nil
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
