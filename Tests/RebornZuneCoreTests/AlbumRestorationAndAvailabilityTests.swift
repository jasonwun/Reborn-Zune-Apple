import AppKit
import SwiftUI
import XCTest
@testable import RebornZuneCore

@MainActor
final class AlbumRestorationAndAvailabilityTests: XCTestCase {
    private var window: NSWindow?

    override func tearDown() async throws {
        AlbumMenuPresentationState.shared.isOpen = false
        window?.orderOut(nil)
        window?.contentView = nil
        window = nil
    }

    private final class FakePlayer: QueuePlayer {
        var volume: Double = 1
        var currentTime: TimeInterval = 0
        var onTimeUpdate: ((TimeInterval, TimeInterval?) -> Void)?
        var onPlaybackStatusChange: ((QueuePlaybackStatus) -> Void)?
        var onItemEnd: (() -> Void)?
        var playCalls = 0
        var firstPath: String?
        func replaceItems(with urls: [URL]) { firstPath = urls.first?.path }
        func play() { playCalls += 1 }
        func pause() {}
        func seek(to seconds: TimeInterval) {}
        func invalidate() {}
    }

    @MainActor
    private final class FakeCenter: NowPlayingCentering {
        func registerCommands(_ handlers: RemoteCommandHandlers) {}
        func update(item: Music?, currentTime: TimeInterval, duration: TimeInterval, rate: Double) {}
    }

    private struct Host: View {
        let album: Album
        let router: ResonantRouter
        let engine: PlaybackEngine
        var trackAvailability: ((Music) async -> TrackAvailability)? = nil
        var size: CGSize

        var body: some View {
            Group {
                if case .album = router.route {
                    AlbumScreen(
                        album: album, spacing: .cozy, engine: engine, router: router,
                        onBack: { if router.canGoBack { router.back() } else { router.go(.albums) } },
                        onArtist: { router.go(.artist($0)) },
                        playlistActions: PlaylistActions(playlists: [], onAdd: { _, _ in }, onNew: { _ in }),
                        trackAvailability: trackAvailability)
                } else {
                    ResonantText("non-album", style: .body)
                }
            }
            .frame(width: size.width, height: size.height)
            .environment(\.resonantWindowSize, size)
        }
    }

    private func makeEngine() -> (PlaybackEngine, FakePlayer) {
        let p = FakePlayer()
        return (PlaybackEngine(playerFactory: { p }, timeSource: { 0 }, nowPlaying: FakeCenter()), p)
    }

    private final class PlayerListBox: @unchecked Sendable {
        var players: [FakePlayer] = []
    }

    private func makeTrackingEngine() -> (PlaybackEngine, PlayerListBox) {
        let box = PlayerListBox()
        let engine = PlaybackEngine(playerFactory: {
            let fp = FakePlayer()
            box.players.append(fp)
            return fp
        }, timeSource: { 0 }, nowPlaying: FakeCenter())
        return (engine, box)
    }

    private func trackStartCount(_ box: PlayerListBox, track: Music) -> Int {
        box.players.filter { $0.playCalls > 0 && $0.firstPath == track.url.path }.count
    }

    private func makeTracks(count: Int, idPrefix: String = "t", zeroPad: Bool = false) -> [Music] {
        (0..<count).map { index in
            let id = zeroPad ? String(format: "\(idPrefix)%02d", index + 1) : "\(idPrefix)\(index + 1)"
            return Music(
                id: id, url: URL(fileURLWithPath: "/tmp/\(id).m4a"),
                title: "Track \(index) for Round Trip",
                artist: "Wayne Holloway", albumArtist: "Wayne Holloway", albumTitle: "Long Island City", year: 2024,
                trackNumber: index + 1, discNumber: 1, duration: 231, artworkData: nil)
        }
    }

    private func makeAlbum(
        id: String = "a01",
        title: String = "Long Island City",
        trackCount: Int = 30,
        idPrefix: String = "t"
    ) -> Album {
        Album(id: id, title: title, albumArtist: "Wayne Holloway", year: 2024,
              tracks: makeTracks(count: trackCount, idPrefix: idPrefix))
    }

    private func mount(
        _ album: Album, router: ResonantRouter, engine: PlaybackEngine,
        size: CGSize, trackAvailability: ((Music) async -> TrackAvailability)? = nil
    ) -> NSWindow {
        if let old = window { old.orderOut(nil); old.contentView = nil }
        let hosting = NSHostingView(rootView: Host(
            album: album, router: router, engine: engine,
            trackAvailability: trackAvailability, size: size))
        hosting.sizingOptions = []
        let win = NSWindow(
            contentRect: NSRect(origin: NSPoint(x: 120, y: 120), size: size),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        win.contentView = hosting
        win.setContentSize(size)
        win.makeKeyAndOrderFront(nil)
        win.makeKey()
        NSApp.activate(ignoringOtherApps: true)
        hosting.layoutSubtreeIfNeeded()
        window = win
        return win
    }

    private func awaitCond(_ timeout: TimeInterval = 3, _ predicate: @MainActor () -> Bool) async -> Bool {
        if predicate() { return true }
        let deadline = Date(timeIntervalSinceNow: timeout)
        while Date() < deadline {
            if Task.isCancelled { return false }
            try? await Task.sleep(for: .milliseconds(5))
            if predicate() { return true }
        }
        return predicate()
    }

    private func awaitValue<T>(_ timeout: TimeInterval, _ body: @MainActor () -> T?) async -> T? {
        if let v = body() { return v }
        let deadline = Date(timeIntervalSinceNow: timeout)
        while Date() < deadline {
            if Task.isCancelled { return nil }
            try? await Task.sleep(for: .milliseconds(5))
            if let v = body() { return v }
        }
        return body()
    }

    private func drainMainActorAndQueue() async {
        await Task { @MainActor in }.value
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.async { c.resume() }
        }
        await Task { @MainActor in }.value
    }

    private func restorationController(in w: NSWindow) -> AlbumRestorationController? {
        var found: AlbumRestorationBridgeNSView?
        func walk(_ v: NSView) {
            if let b = v as? AlbumRestorationBridgeNSView { found = b }
            for s in v.subviews { walk(s) }
        }
        if let cv = w.contentView { walk(cv) }
        return found?.controller
    }

    private func findScroll(_ v: NSView) -> NSScrollView? {
        if let sv = v as? NSScrollView { return sv }
        for sub in v.subviews { if let f = findScroll(sub) { return f } }
        return nil
    }

    private func rectInContent(_ v: NSView, _ w: NSWindow) -> CGRect {
        v.convert(v.bounds, to: w.contentView)
    }

    private func kvps(in w: NSWindow, onlyAccepting: Bool = true) -> [NSView] {
        var out: [NSView] = []
        func walk(_ v: NSView) {
            if (!onlyAccepting || v.acceptsFirstResponder), String(describing: type(of: v)) == "KeyViewProxy" { out.append(v) }
            for s in v.subviews { walk(s) }
        }
        if let cv = w.contentView { walk(cv) }
        return out
    }

    private func rowBodyDocYs(in w: NSWindow, scroll: NSScrollView) -> [CGFloat] {
        var out: [CGFloat] = []
        let clipY = scroll.contentView.bounds.origin.y
        let scrollTop = rectInContent(scroll.contentView, w).minY
        func walk(_ v: NSView) {
            if v is TrackRowPointerNSView {
                let r = rectInContent(v, w)
                if r.width > 500 && abs(r.height - 56) < 1 { out.append(clipY + (r.minY - scrollTop)) }
            }
            for sub in v.subviews { walk(sub) }
        }
        if let cv = w.contentView { walk(cv) }
        return out.sorted()
    }

    private func rowZeroDocY(in win: NSWindow, scroll: NSScrollView) async -> CGFloat? {
        let saved = scroll.contentView.bounds.origin.y
        setClipY(0, in: win)
        guard (await awaitCond(2.5) { abs(scroll.contentView.bounds.origin.y) <= 0.5 && self.rowBodyDocYs(in: win, scroll: scroll).count >= 3 }) else { return nil }
        let zero = rowBodyDocYs(in: win, scroll: scroll).min()
        setClipY(saved, in: win)
        return zero
    }

    private func rowControlKVP(rowIndex: Int, options: Bool, row0DocY: CGFloat, in w: NSWindow) -> NSView? {
        guard let scroll = findScroll(w.contentView!) else { return nil }
        let clipY = scroll.contentView.bounds.origin.y
        let scrollTop = rectInContent(scroll.contentView, w).minY
        var rowBodies: [CGRect] = []
        func walkBodies(_ v: NSView) {
            if v is TrackRowPointerNSView {
                let r = rectInContent(v, w)
                if r.width > 500 && abs(r.height - 56) < 1 {
                    let docY = clipY + (r.minY - scrollTop)
                    if abs(docY - (row0DocY + CGFloat(rowIndex) * 56)) < 1.0 { rowBodies.append(r) }
                }
            }
            for sub in v.subviews { walkBodies(sub) }
        }
        if let cv = w.contentView { walkBodies(cv) }
        guard let body = rowBodies.first else { return nil }
        let candidates = kvps(in: w, onlyAccepting: false).filter { c in
            let f = rectInContent(c, w)
            if options {
                return abs(f.width - 84) < 2 && abs(f.height - 56) < 2 && abs(f.midY - body.midY) < 10
            } else {
                return abs(f.height - CollectionTrackRowLayout.albumTitleLineHeight) < 1.5
                    && f.minX >= body.minX - 1 && f.maxX <= body.maxX
                    && abs(f.midY - body.midY) < 16
            }
        }
        return candidates.sorted { rectInContent($0, w).minX < rectInContent($1, w).minX }.first
    }

    private func anchorFrame(_ target: DetailFocusTarget, in win: NSWindow) -> CGRect? {
        guard let cv = win.contentView, let a = AlbumFocusTargetLookup.anchor(for: target, in: cv) else { return nil }
        return a.convert(a.bounds, to: win.contentView)
    }

    private func setClipY(_ y: CGFloat, in win: NSWindow) {
        guard let scroll = findScroll(win.contentView!) else { return }
        scroll.contentView.scroll(to: NSPoint(x: 0, y: y))
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    // MARK: - AC5 exact restoration

    func testAlbumRoundTripExactClipFocusAndRouterRestorationAcrossSpecSizes() async throws {
        let sizes = [CGSize(width: 900, height: 600), CGSize(width: 1100, height: 700), CGSize(width: 1440, height: 900)]
        for size in sizes {
            let album = makeAlbum()
            for kind in ["track", "options", "artistCredit"] {
                let router = ResonantRouter(initial: .album(album.id))
                let (engine, _) = makeEngine()
                let scrollY: CGFloat = kind == "artistCredit" ? 0 : 140
                let targetID = album.tracks[4].id
                router.updateAlbumDetailState(for: album.id) { st in
                    st.scrollOffset = scrollY
                    st.focusedTarget = kind == "track" ? .track(targetID)
                        : kind == "options" ? .options(targetID) : .artistCredit
                }
                let win = mount(album, router: router, engine: engine, size: size)
                guard let scroll = findScroll(win.contentView!) else { XCTFail("no scrollView"); return }
                let expectedFocus: DetailFocusTarget = kind == "track" ? .track(targetID)
                    : kind == "options" ? .options(targetID) : .artistCredit
                _ = await awaitCond(3) { self.rowBodyDocYs(in: win, scroll: scroll).count >= 3 }
                guard let r0 = await rowZeroDocY(in: win, scroll: scroll) else {
                    XCTFail("row0 docY unavailable"); continue
                }

                let initialReady = await awaitCond(4) {
                    guard abs(scroll.contentView.bounds.origin.y - scrollY) <= 0.5,
                          abs(router.albumDetailState(for: album.id).scrollOffset - scrollY) <= 0.5,
                          router.albumDetailState(for: album.id).focusedTarget == expectedFocus,
                          let fr = win.firstResponder as? NSView else { return false }
                    if kind != "artistCredit" {
                        guard let expectedKVP = self.rowControlKVP(
                            rowIndex: 4, options: kind == "options", row0DocY: r0, in: win) else { return false }
                        let ef = self.rectInContent(expectedKVP, win), ff = self.rectInContent(fr, win)
                        return AlbumFocusTargetLookup.rectsMatch(ef, ff)
                    }
                    return self.rectInContent(fr, win).width > 20
                }
                XCTAssertTrue(initialReady, "\(Int(size.width))x\(Int(size.height)) \(kind): initial baseline real clip=\(scroll.contentView.bounds.origin.y) router=\(router.albumDetailState(for: album.id).scrollOffset) fr=\(String(describing: (win.firstResponder as? NSView).map { self.rectInContent($0, win) }))")
                guard initialReady else { continue }
                let beforeFrame = rectInContent(win.firstResponder as! NSView, win)

                router.go(.artist(album.albumArtist))
                let wentArtistRoute = await awaitCond { if case .artist = router.route { return true }; return false }
                XCTAssertTrue(wentArtistRoute)
                router.back()

                let restored = await awaitCond(4) {
                    guard let liveScroll = self.findScroll(win.contentView!) else { return false }
                    let liveClipY = liveScroll.contentView.bounds.origin.y
                    guard router.route == .album(album.id),
                          abs(liveClipY - scrollY) <= 0.5,
                          abs(router.albumDetailState(for: album.id).scrollOffset - scrollY) <= 0.5,
                          router.albumDetailState(for: album.id).focusedTarget == expectedFocus,
                          let fr = win.firstResponder as? NSView else { return false }
                    return AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), beforeFrame)
                }
                let liveClipAfter = findScroll(win.contentView!)?.contentView.bounds.origin.y ?? -1
                XCTAssertEqual(restorationController(in: win)?.didHitAbortTimeout, false, "restoration finished by readiness events, never by abort guard")
                XCTAssertTrue(restored, "\(Int(size.width))x\(Int(size.height)) \(kind) exact round-trip failed on live NSScrollView: clipY=\(liveClipAfter) (want \(scrollY)), routerY=\(router.albumDetailState(for: album.id).scrollOffset), fr=\(String(describing: (win.firstResponder as? NSView).map { self.rectInContent($0, win) })) (want \(beforeFrame))")
            }
        }
    }

    func testRoundTripAt1100RestoresBottomClampedA01_07Row() async throws {
        let size = CGSize(width: 1100, height: 700)
        let probeTracks = makeTracks(count: 20, idPrefix: "a01-", zeroPad: true)
        let probeRouter = ResonantRouter(initial: .album("a01"))
        let (probeEngine, _) = makeEngine()
        let probeAlbum = Album(id: "a01", title: "Long Island City", albumArtist: "Wayne Holloway", year: 2024, tracks: probeTracks)
        let probeWin = mount(probeAlbum, router: probeRouter, engine: probeEngine, size: size)
        guard let probeScroll = findScroll(probeWin.contentView!), let probeR0 = await rowZeroDocY(in: probeWin, scroll: probeScroll) else {
            return XCTFail("no probe geometry")
        }
        let baseDocH = probeScroll.documentView!.bounds.height - CGFloat(probeTracks.count) * 56
        let viewH = probeScroll.contentView.bounds.height
        let baseMaxOffset = baseDocH - viewH
        let desiredMaxOffset = probeR0 + 6 * 56 - (viewH - 90)
        let nTracks = max(9, min(20, Int(round((desiredMaxOffset - baseMaxOffset) / 56)) + 1))
        let maxOffset = max(0, baseMaxOffset + CGFloat(nTracks) * 56)
        let album = Album(id: "a01", title: "Long Island City", albumArtist: "Wayne Holloway", year: 2024, tracks: Array(probeTracks.prefix(nTracks)))
        probeWin.orderOut(nil)
        window?.contentView = NSView()

        for kind in ["track", "options"] {
            let router = ResonantRouter(initial: .album(album.id))
            let (engine, _) = makeEngine()
            let expectedFocus: DetailFocusTarget = kind == "track" ? .track("a01-07") : .options("a01-07")
            router.updateAlbumDetailState(for: album.id) { st in
                st.scrollOffset = maxOffset
                st.focusedTarget = expectedFocus
            }
            let win = mount(album, router: router, engine: engine, size: size)
            guard let scroll = findScroll(win.contentView!) else { return XCTFail("no scroll") }
            let settled = await awaitCond(3) {
                guard let fr = win.firstResponder as? NSView, let af = self.anchorFrame(expectedFocus, in: win) else { return false }
                return AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), af)
                    && abs(scroll.contentView.bounds.origin.y - maxOffset) <= 0.5
                    && router.albumDetailState(for: album.id).focusedTarget == expectedFocus
            }
            XCTAssertTrue(settled, "baseline restoration to bottom-clamped a01-07 \(kind) settled (nTracks=\(nTracks), clipY=\(scroll.contentView.bounds.origin.y), expectedOffset=\(maxOffset))")
            guard settled else { continue }
            let beforeFrame = rectInContent(win.firstResponder as! NSView, win)
            let beforeScroll = scroll.contentView.bounds.origin.y
            XCTAssertEqual(beforeScroll, maxOffset, accuracy: 0.5)

            router.go(.artist("Wayne Holloway"))
            let wentArtistRoute = await awaitCond { if case .artist = router.route { return true }; return false }
                XCTAssertTrue(wentArtistRoute)
            router.back()

            let restored = await awaitCond(4) {
                guard let liveScroll = self.findScroll(win.contentView!), let fr = win.firstResponder as? NSView else { return false }
                let liveY = liveScroll.contentView.bounds.origin.y
                return router.route == .album(album.id)
                    && abs(liveY - beforeScroll) <= 0.5
                    && abs(router.albumDetailState(for: album.id).scrollOffset - beforeScroll) <= 0.5
                    && router.albumDetailState(for: album.id).focusedTarget == expectedFocus
                    && AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), beforeFrame)
            }
            let liveYAfter = findScroll(win.contentView!)?.contentView.bounds.origin.y ?? -1
            XCTAssertTrue(restored, "1100 bottom-clamped a01-07 \(kind) exact restore failed on live NSScrollView: clipY=\(liveYAfter) before=\(beforeScroll) routerY=\(router.albumDetailState(for: album.id).scrollOffset) fr=\(String(describing: (win.firstResponder as? NSView).map { self.rectInContent($0, win) })) before=\(beforeFrame)")
        }
    }

    func testClipPerturbationDuringInitialRestoreConvergesToSavedOffset() async throws {
        let size = CGSize(width: 1440, height: 900)
        let album = makeAlbum()
        let targetID = album.tracks[4].id
        let router = ResonantRouter(initial: .album(album.id))
        let (engine, _) = makeEngine()
        router.updateAlbumDetailState(for: album.id) { st in
            st.scrollOffset = 140
            st.focusedTarget = .track(targetID)
        }
        let win = mount(album, router: router, engine: engine, size: size)
        guard let scroll = findScroll(win.contentView!) else { return XCTFail("no scrollView") }
        // Inject perturbation immediately after mount (first restoration window, no wall-clock delay).
        setClipY(420, in: win)
        let converged = await awaitCond(3) {
            abs(scroll.contentView.bounds.origin.y - 140) <= 0.5
                && abs(router.albumDetailState(for: album.id).scrollOffset - 140) <= 0.5
                && router.albumDetailState(for: album.id).focusedTarget == .track(targetID)
                && (win.firstResponder as? NSView).map { self.rectInContent($0, win).height <= 26.5 } == true
        }
        XCTAssertEqual(restorationController(in: win)?.didHitAbortTimeout, false, "perturbation convergence never used abort timeout")
        XCTAssertTrue(converged, "mid-restore clip shift to 420 must converge back to saved 140 in real clip and router; got clipY=\(scroll.contentView.bounds.origin.y) routerY=\(router.albumDetailState(for: album.id).scrollOffset)")
    }

    private func headerActionKVPs(in win: NSWindow) -> [NSView] {
        guard let scroll = findScroll(win.contentView!) else { return [] }
        let sr = rectInContent(scroll.contentView, win)
        let candidates = kvps(in: win).filter {
            let r = rectInContent($0, win)
            return r.minY >= sr.minY && r.maxY <= sr.maxY && abs(r.height - 36) < 2 && r.width > 30
        }
        guard let first = candidates.min(by: { rectInContent($0, win).minY < rectInContent($1, win).minY }) else { return [] }
        let firstMidY = rectInContent(first, win).midY
        return candidates.filter { abs(rectInContent($0, win).midY - firstMidY) < 3 }
            .sorted { rectInContent($0, win).minX < rectInContent($1, win).minX }
    }

    func testBlurFromOptionsToShufflePersistsShuffleAndBlurToChromeClearsStaleTarget() async throws {
        for destination in ["shuffle", "chrome"] {
            let album = makeAlbum()
            let router = ResonantRouter(initial: .album(album.id))
            let (engine, _) = makeEngine()
            let oid = album.tracks[2].id
            router.updateAlbumDetailState(for: album.id) { $0.focusedTarget = .options(oid) }
            let win = mount(album, router: router, engine: engine, size: CGSize(width: 1100, height: 700))
            let initialFocusSettled = await awaitCond(3) {
                guard let fr = win.firstResponder as? NSView,
                      let af = self.anchorFrame(.options(oid), in: win) else { return false }
                return AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), af)
                    && router.albumDetailState(for: album.id).focusedTarget == .options(oid)
            }
            XCTAssertTrue(initialFocusSettled, "initial options focus restored to anchor frame")

            // Helper delivers harmless non-activating F19 key pair (keyCode 80, no app shortcut, never button activation/focus move)
            // through NSApp.sendEvent so bridge local .keyDown monitor runs syncPersistedFocusFromResponder on live responder.
            func sendFocusSyncKeyThroughAppEvents() async {
                for type in [NSEvent.EventType.keyDown, .keyUp] {
                    if let ev = NSEvent.keyEvent(
                        with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: win.windowNumber, context: nil, characters: type == .keyDown ? "\u{F6A0}" : "\u{F6A0}",
                        charactersIgnoringModifiers: "\u{F6A0}", isARepeat: false, keyCode: 80) {
                        NSApp.sendEvent(ev)
                    }
                }
                await drainMainActorAndQueue()
            }

            if destination == "shuffle" {
                let actions = headerActionKVPs(in: win)
                guard actions.count >= 2 else { return XCTFail("expected header action KVPs, got \(actions.count)") }
                _ = win.makeFirstResponder(actions[1])
                await sendFocusSyncKeyThroughAppEvents()
                let persistedShuffle = await awaitCond(2) {
                    router.albumDetailState(for: album.id).focusedTarget == .shuffle
                        && AlbumFocusTargetLookup.targetFromFirstResponder(in: win) == .shuffle
                }
                XCTAssertTrue(persistedShuffle, "moving focus from options to Shuffle persists .shuffle via bridge key-event focus sync; got \(String(describing: router.albumDetailState(for: album.id).focusedTarget)) responderTarget=\(String(describing: AlbumFocusTargetLookup.targetFromFirstResponder(in: win)))")
            } else {
                // Pick a visible chrome KVP that truly resolves to no focus anchor target.
                let chromeCandidates = kvps(in: win).filter { c in
                    c.acceptsFirstResponder && !c.isHiddenOrHasHiddenAncestor && c.window === win
                        && self.rectInContent(c, win).height <= 50
                }
                var chosenChrome: NSView?
                for cand in chromeCandidates {
                    if cand === win.firstResponder { continue }
                    if win.makeFirstResponder(cand), AlbumFocusTargetLookup.targetFromFirstResponder(in: win) == nil {
                        chosenChrome = cand
                        break
                    }
                }
                guard let chosenChrome else {
                    return XCTFail("no non-anchor chrome KVP accepted AppKit focus; candidates=\(chromeCandidates.count)")
                }
                XCTAssertNil(AlbumFocusTargetLookup.targetFromFirstResponder(in: win), "chrome KVP responder is on non-anchor control")
                XCTAssertNotNil(router.albumDetailState(for: album.id).focusedTarget, "router had non-nil target before blur sync (non-vacuous)")
                await sendFocusSyncKeyThroughAppEvents()
                let cleared = await awaitCond(2) { router.albumDetailState(for: album.id).focusedTarget == nil }
                XCTAssertTrue(cleared, "moving focus from options to chrome must clear stale focusedTarget via bridge focus sync; got \(String(describing: router.albumDetailState(for: album.id).focusedTarget)); responder=\(String(describing: (win.firstResponder as? NSView).map { rectInContent($0, win) }))")
                XCTAssertNil(router.albumDetailState(for: album.id).focusedTarget)
            }
        }
    }

    // MARK: - Availability concurrency, pending intent and missing safety

    private final class AvailabilityRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var startedIDs: [String] = []
        private var continuations: [String: CheckedContinuation<TrackAvailability, Never>] = [:]
        private var earlyResults: [String: TrackAvailability] = [:]
        let gatedIDs: Set<String>

        init(gatedIDs: Set<String>) { self.gatedIDs = gatedIDs }

        private func sync<T>(_ body: () -> T) -> T {
            lock.lock(); defer { lock.unlock() }
            return body()
        }

        func check(_ track: Music) async -> TrackAvailability {
            if gatedIDs.contains(track.id) {
                if let early = sync({ () -> TrackAvailability? in earlyResults.removeValue(forKey: track.id) }) {
                    return early
                }
                return await withCheckedContinuation { cont in
                    self.sync {
                        self.startedIDs.append(track.id)
                        self.continuations[track.id] = cont
                    }
                }
            }
            self.sync { self.startedIDs.append(track.id) }
            return .available
        }

        func started() -> [String] { sync { startedIDs } }

        func resolve(_ trackID: String, to value: TrackAvailability) {
            let cont = sync { () -> CheckedContinuation<TrackAvailability, Never>? in
                if let c = continuations.removeValue(forKey: trackID) { return c }
                earlyResults[trackID] = value
                return nil
            }
            cont?.resume(returning: value)
        }
    }

    func testAvailabilityChecksAreConcurrentSoSlowTrackDoesNotBlockLaterTracks() async throws {
        let album = makeAlbum(trackCount: 12)
        let slowID = album.tracks[0].id
        let rec = AvailabilityRecorder(gatedIDs: [slowID])
        let router = ResonantRouter(initial: .album(album.id))
        let (engine, _) = makeEngine()
        _ = mount(album, router: router, engine: engine, size: CGSize(width: 1100, height: 700), trackAvailability: { t in
            await rec.check(t)
        })
        let allStarted = await awaitCond(2.5) { Set(rec.started()).count == album.tracks.count }
        XCTAssertTrue(allStarted, "all track availability checks must start without waiting for slow track 0; started count=\(rec.started().count)")
        rec.resolve(slowID, to: .missing)
    }

    func testPendingTrackReturnDefersUntilAvailableAndPlaysOnce() async throws {
        let album = makeAlbum(trackCount: 12)
        let t1 = album.tracks[1]
        let rec = AvailabilityRecorder(gatedIDs: [t1.id])
        let router = ResonantRouter(initial: .album(album.id))
        let (engine, player) = makeEngine()
        let win = mount(album, router: router, engine: engine, size: CGSize(width: 1100, height: 700), trackAvailability: { t in
            await rec.check(t)
        })
        guard let scroll = findScroll(win.contentView!) else { return XCTFail("no scroll") }
        let assertVal2 = await awaitCond(2.5) { rec.started().contains(t1.id) && self.rowBodyDocYs(in: win, scroll: scroll).count >= 4 }
        XCTAssertTrue(assertVal2)
        guard let r0 = await rowZeroDocY(in: win, scroll: scroll),
              let t1KVP = await awaitValue(2, { self.rowControlKVP(rowIndex: 1, options: false, row0DocY: r0, in: win) }) else {
            return XCTFail("no t1 kvp")
        }
        win.makeFirstResponder(t1KVP)
        let assertVal3 = await awaitCond(2) { router.albumDetailState(for: album.id).focusedTarget == .track(t1.id) }
        XCTAssertTrue(assertVal3)
        sendKeyToApp(win, type: .keyDown, keyCode: 36, chars: "\r")
        sendKeyToApp(win, type: .keyUp, keyCode: 36, chars: "\r")
        XCTAssertEqual(player.playCalls, 0, "pending track must not start playback before availability resolves")

        rec.resolve(t1.id, to: .available)
        let playedAvailable = await awaitCond(3) { player.playCalls == 1 && engine.currentItem?.id == t1.id }
        XCTAssertTrue(playedAvailable, "pending play intent must execute once availability resolves .available; playCalls=\(player.playCalls) item=\(String(describing: engine.currentItem?.id))")
    }

    func testPendingPlayModelMissingNeverPlaysAndQueuesExcludeConfirmedMissing() throws {
        let album = makeAlbum(trackCount: 6)
        let tracks = album.tracks
        let model = AlbumTrackAvailabilityModel(hasProvider: true)
        _ = model.applyResolved(trackID: tracks[0].id, value: .missing, tracks: tracks)
        for i in 1..<6 { _ = model.applyResolved(trackID: tracks[i].id, value: .available, tracks: tracks) }
        XCTAssertEqual(model.playableTracks(from: tracks).map(\.id), tracks.dropFirst().map(\.id),
                       "playableTracks with resolved available tracks excludes only confirmed missing track 0")

        // Pure single-track deferred intent resolving .available: queue excludes confirmed missing, target index matches.
        let mSingle = AlbumTrackAvailabilityModel(hasProvider: true)
        _ = mSingle.applyResolved(trackID: tracks[0].id, value: .missing, tracks: tracks)
        _ = mSingle.applyResolved(trackID: tracks[2].id, value: .missing, tracks: tracks)
        let d1 = mSingle.playDecision(for: tracks[4].id, tracks: tracks)
        XCTAssertEqual(d1, .deferUntilAvailable)
        XCTAssertEqual(mSingle.pendingPlayTrackID, tracks[4].id)
        let start = mSingle.applyResolved(trackID: tracks[4].id, value: .available, tracks: tracks)
        XCTAssertNotNil(start)
        XCTAssertEqual(start?.queue.map(\.id), [tracks[4].id],
                       "only resolved non-missing target enters immediate start queue while others still pending")
        XCTAssertEqual(start?.startIndex, 0, "only resolved non-missing target enters immediate start queue so startIndex is 0")
        XCTAssertEqual(start?.queue.first?.id, tracks[4].id)
        XCTAssertFalse(start?.queue.contains(tracks[0]) ?? true, "missing track 0 not in start queue")
        XCTAssertFalse(start?.queue.contains(tracks[2]) ?? true, "missing track 2 not in start queue")
        XCTAssertNil(mSingle.pendingPlayTrackID)

        // Missing deferred resolution never plays and clears intent:
        let mMissing = AlbumTrackAvailabilityModel(hasProvider: true)
        XCTAssertEqual(mMissing.playDecision(for: tracks[2].id, tracks: tracks), .deferUntilAvailable)
        XCTAssertNil(mMissing.applyResolved(trackID: tracks[2].id, value: .missing, tracks: tracks))
        XCTAssertNil(mMissing.pendingPlayTrackID)
        XCTAssertEqual(mMissing.playDecision(for: tracks[2].id, tracks: tracks), .doNotPlay)
    }

    private func sendKeyToApp(_ win: NSWindow, type: NSEvent.EventType, keyCode: UInt16, chars: String) {
        guard let ev = NSEvent.keyEvent(
            with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: win.windowNumber, context: nil, characters: type == .keyDown ? chars : "",
            charactersIgnoringModifiers: chars, isARepeat: false, keyCode: keyCode) else { return }
        NSApp.sendEvent(ev)
    }

    // MARK: - Menu presentation state races

    func testMenuPresentationIsOpenSurvivesImmediateSecondPresentation() async throws {
        let s = AlbumMenuPresentationState.shared
        s.isOpen = false
        s.isOpen = true
        s.closeAfterDismissal()
        s.isOpen = true
        await drainMainActorAndQueue()
        XCTAssertTrue(s.isOpen, "an earlier menu's deferred isOpen=false clear must not clear a newly presented menu's isOpen")
        s.isOpen = false
    }


    func testEscapeMonitorOnlyRespondsToKeyEventsInOwnWindow() async throws {
        var firstEscCount = 0
        var secondEscCount = 0
        let size = CGSize(width: 300, height: 160)
        func makeWin(x: CGFloat, _ view: some View) -> NSWindow {
            let hosting = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
            let w = NSWindow(contentRect: NSRect(x: x, y: 200, width: size.width, height: size.height),
                             styleMask: [.titled], backing: .buffered, defer: false)
            w.contentView = hosting
            w.orderFrontRegardless()
            return w
        }
        let w1 = makeWin(x: 100, ResonantEscapeKeyMonitor(isActive: true, onEscape: { firstEscCount += 1 }))
        let w2 = makeWin(x: 500, ResonantEscapeKeyMonitor(isActive: true, onEscape: { secondEscCount += 1 }))
        defer {
            for w in [w1, w2] { w.orderOut(nil); w.contentView = nil }
        }
        await drainMainActorAndQueue()
        XCTAssertNotEqual(w1.windowNumber, w2.windowNumber)

        func sendEscPair(to w: NSWindow) {
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                let ev = NSEvent.keyEvent(
                    with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: w.windowNumber, context: nil, characters: type == .keyDown ? "\u{1b}" : "",
                    charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)!
                XCTAssertEqual(ev.windowNumber, w.windowNumber)
                NSApp.sendEvent(ev)
            }
        }

        // Full Esc keyDown + keyUp into window 2: triggers only window 2's monitor exactly once.
        w2.makeKey()
        sendEscPair(to: w2)
        let w2Handled = await awaitCond(2) { secondEscCount == 1 }
        await drainMainActorAndQueue()
        XCTAssertTrue(w2Handled, "window 2 Esc keyDown+keyUp must reach window 2 monitor")
        XCTAssertEqual(firstEscCount, 0, "Escape sent to window 2 must not trigger window 1's Escape monitor")
        XCTAssertEqual(secondEscCount, 1)

        // keyUp alone on window 2 must not increment Escape count (monitor handles keyDown only).
        if let upOnly = NSEvent.keyEvent(
            with: .keyUp, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: w2.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "\u{1b}",
            isARepeat: false, keyCode: 53) {
            NSApp.sendEvent(upOnly)
        }
        await drainMainActorAndQueue()
        XCTAssertEqual(secondEscCount, 1, "keyUp alone never triggers Escape monitor")

        // Full Esc pair into window 1: triggers only window 1, leaving window 2 at 1.
        w1.makeKey()
        sendEscPair(to: w1)
        let w1Handled = await awaitCond(2) { firstEscCount == 1 }
        await drainMainActorAndQueue()
        XCTAssertTrue(w1Handled)
        XCTAssertEqual(firstEscCount, 1)
        XCTAssertEqual(secondEscCount, 1)

        XCTAssertTrue(w1.windowNumber > 0 && w2.windowNumber > 0 && w1.windowNumber != w2.windowNumber, "both windows have valid distinct windowNumbers")
    }

    func testUserClickDuringInitialRestorationStopsLaterScrollOverride() async throws {
        let album = makeAlbum(trackCount: 40)
        let deepTargetID = album.tracks[25].id
        let router = ResonantRouter(initial: .album(album.id))
        let (engine, _) = makeEngine()
        router.updateAlbumDetailState(for: album.id) { st in
            st.scrollOffset = 900
            st.focusedTarget = .options(deepTargetID)
        }
        let win = mount(album, router: router, engine: engine, size: CGSize(width: 1440, height: 900))
        guard let scroll = findScroll(win.contentView!) else { return XCTFail("no scroll") }
        // Deliver a user left-mouse-down during pending restoration (mouseDown only; buttons fire on mouseUp).
        await drainMainActorAndQueue()
        if let down = NSEvent.mouseEvent(
            with: .leftMouseDown, location: NSPoint(x: 700, y: 18), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber,
            context: nil, eventNumber: 42, clickCount: 1, pressure: 1) {
            NSApp.sendEvent(down)
        }
        // User scrolls to a new position afterwards; must never snap back to 900.
        await drainMainActorAndQueue()
        setClipY(333, in: win)
        let settledToUser = await awaitCond(2) {
            abs(scroll.contentView.bounds.origin.y - 333) <= 0.5
                && abs(router.albumDetailState(for: album.id).scrollOffset - 333) <= 0.5
        }
        XCTAssertTrue(settledToUser, "user scroll after interruption must persist; clipY=\(scroll.contentView.bounds.origin.y) routerY=\(router.albumDetailState(for: album.id).scrollOffset)")
        let snappedBack = await awaitCond(0.3) { abs(scroll.contentView.bounds.origin.y - 333) > 0.5 }
        XCTAssertFalse(snappedBack, "user scroll must never be snapped back to restoration target during observation window")
        XCTAssertEqual(scroll.contentView.bounds.origin.y, 333, accuracy: 0.5, "user scroll position must not be snapped back after restoration window")
        XCTAssertEqual(router.albumDetailState(for: album.id).scrollOffset, 333, accuracy: 0.5)
    }

    func testAvailabilityLoaderCancelDropsLateInFlightResults() async throws {
        let album = makeAlbum(trackCount: 4)
        let t0 = album.tracks[0]
        let rec = AvailabilityRecorder(gatedIDs: [t0.id])
        let loader = TrackAvailabilityLoader()
        var applied: [String] = []
        loader.start(tracks: album.tracks, provider: { t in await rec.check(t) }) { track, _ in
            applied.append(track.id)
        }
        let started = await awaitCond(2) { rec.started().contains(t0.id) }
        XCTAssertTrue(started, "worker started gated track before cancellation")
        loader.cancel()
        rec.resolve(t0.id, to: .available)
        await loader.waitForWorkersToFinish()
        XCTAssertFalse(applied.contains(t0.id), "cancelled availability load must not apply a late result from a gated track; applied=\(applied)")

        // Uncancelled control with same gate: resolution after release delivers result once.
        let recControl = AvailabilityRecorder(gatedIDs: [t0.id])
        let controlLoader = TrackAvailabilityLoader()
        var controlApplied: [String] = []
        controlLoader.start(tracks: album.tracks, provider: { t in await recControl.check(t) }) { track, _ in
            controlApplied.append(track.id)
        }
        let controlStarted = await awaitCond(2) { recControl.started().contains(t0.id) }
        XCTAssertTrue(controlStarted)
        recControl.resolve(t0.id, to: .available)
        await controlLoader.waitForWorkersToFinish()
        XCTAssertEqual(controlApplied.filter { $0 == t0.id }.count, 1,
                       "uncancelled control delivers t0 once after gate release; got \(controlApplied)")
        controlLoader.cancel()
    }

    func testRestorationNeverStealsFocusBackBetweenExplicitSteps() async throws {
        let album = makeAlbum()
        let targetID = album.tracks[1].id
        let router = ResonantRouter(initial: .album(album.id))
        let (engine, _) = makeEngine()
        let win = mount(album, router: router, engine: engine, size: CGSize(width: 1100, height: 700))
        guard let scroll = findScroll(win.contentView!), let content = win.contentView else { return XCTFail("no scroll/content") }
        let assertVal4 = await awaitCond(2.5) { self.anchorFrame(.track(targetID), in: win) != nil }
        XCTAssertTrue(assertVal4)
        guard let targetFrame = anchorFrame(.track(targetID), in: win),
              let externalKVP = headerActionKVPs(in: win).dropFirst().first else {
            return XCTFail("missing target anchor or external control")
        }
        let externalRect = rectInContent(externalKVP, win)
        XCTAssertFalse(AlbumFocusTargetLookup.rectsMatch(targetFrame, externalRect))

        var st = AlbumDetailState()
        st.scrollOffset = scroll.contentView.bounds.origin.y
        st.focusedTarget = .track(targetID)
        let controller = AlbumRestorationController(restored: st)
        var finished = false
        let onFinished: (CGFloat, DetailFocusTarget?) -> Void = { _, _ in finished = true }

        // Drive explicit steps until target focus is first reached (never past a finish).
        for _ in 0..<5 {
            if let fr = win.firstResponder as? NSView, AlbumFocusTargetLookup.rectsMatch(rectInContent(fr, win), targetFrame) {
                break
            }
            _ = controller.step(scrollView: scroll, contentView: content, window: win, onProgress: { _ in }, onFinished: onFinished)
        }
        guard let fr1 = win.firstResponder as? NSView else { return XCTFail("no firstResponder after initial step") }
        XCTAssertTrue(AlbumFocusTargetLookup.rectsMatch(rectInContent(fr1, win), targetFrame), "controller step reached target focus")
        XCTAssertTrue(controller.isRestoring && !finished, "controller still pending confirmation step before external focus move")

        // External actor moves focus to header control while restoration confirmation is still pending.
        win.makeFirstResponder(externalKVP)
        guard let frExt = win.firstResponder as? NSView else { return XCTFail("no external firstResponder") }
        let externalAfterMove = rectInContent(frExt, win)
        XCTAssertTrue(AlbumFocusTargetLookup.rectsMatch(externalAfterMove, externalRect), "external focus moved to non-target control")
        XCTAssertTrue(controller.isRestoring, "no controller step ran during external move")

        // Next controller step must NOT steal focus back from the external control.
        _ = controller.step(scrollView: scroll, contentView: content, window: win, onProgress: { _ in }, onFinished: onFinished)
        guard let fr2 = win.firstResponder as? NSView else { return XCTFail("lost firstResponder after step 2") }
        XCTAssertTrue(AlbumFocusTargetLookup.rectsMatch(rectInContent(fr2, win), externalAfterMove),
                      "late restoration step must never override external focus change; fr moved back to \(rectInContent(fr2, win))")
    }

    func testRestorationControllerStepRequestsFollowUpWhileTargetNotYetReached() async throws {
        let album = makeAlbum()
        let targetID = album.tracks[3].id
        let router = ResonantRouter(initial: .album(album.id))
        let (engine, _) = makeEngine()
        let size = CGSize(width: 1100, height: 700)
        let hosting = NSHostingView(rootView: Host(album: album, router: router, engine: engine, size: size)
            .frame(width: size.width, height: size.height))
        let win = NSWindow(contentRect: NSRect(origin: NSPoint(x: 140, y: 140), size: size), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        win.contentView = hosting
        win.setContentSize(size)
        hosting.layoutSubtreeIfNeeded()
        // Deliberately keep window ordered out (isVisible == false) for first steps.
        window = win
        guard let scroll = findScroll(hosting), let content = win.contentView else { return XCTFail("no scroll/content before window visible") }
        _ = hosting

        var st = AlbumDetailState()
        st.scrollOffset = 140
        st.focusedTarget = .track(targetID)
        let controller = AlbumRestorationController(restored: st)
        let step1 = controller.step(scrollView: scroll, contentView: content, window: win, onProgress: { _ in }, onFinished: { _, _ in })
        XCTAssertTrue(step1 && controller.isRestoring, "controller must request follow-up turns while window/target is not yet restored instead of stopping")

        // Also pin consumeBudget follow-up contract on an unmaterialized far-row anchor pass.
        let farID = album.tracks[29].id
        if AlbumFocusTargetLookup.anchor(for: .track(farID), in: content) == nil {
            var farSt = AlbumDetailState()
            farSt.scrollOffset = scroll.contentView.bounds.origin.y
            farSt.focusedTarget = .track(farID)
            let farController = AlbumRestorationController(restored: farSt)
            let farStep = farController.step(scrollView: scroll, contentView: content, window: win, onProgress: { _ in }, onFinished: { _, _ in })
            XCTAssertTrue(farStep && farController.isRestoring, "anchor-not-materialized pass must return follow-up=true via consumeBudget")
        } else {
            XCTFail("expected far row 29 anchor to be unmaterialized at initial top clip")
        }

        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        let converged = await awaitCond(4) {
            _ = controller.step(scrollView: scroll, contentView: content, window: win, onProgress: { _ in }, onFinished: { _, _ in })
            return !controller.isRestoring
                && abs(scroll.contentView.bounds.origin.y - 140) <= 0.5
                && (win.firstResponder as? NSView).map { self.rectInContent($0, win).height <= 26.5 } == true
        }
        XCTAssertTrue(converged, "restoration must complete once window becomes visible and target focusable")
    }

    func testRestorationBridgeSurvivesInvisibleMountThenNonKeyOrderFront() async throws {
        let album = makeAlbum()
        let router = ResonantRouter(initial: .album(album.id))
        let (engine, _) = makeEngine()
        let targetID = album.tracks[4].id
        router.updateAlbumDetailState(for: album.id) { st in
            st.scrollOffset = 300
            st.focusedTarget = .track(targetID)
        }
        let size = CGSize(width: 1100, height: 700)
        let hosting = NSHostingView(rootView: Host(album: album, router: router, engine: engine, size: size))
        hosting.sizingOptions = []
        let win = NSWindow(contentRect: NSRect(origin: NSPoint(x: 160, y: 160), size: size), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        win.contentView = hosting
        win.setContentSize(size)
        window = win
        // Bridge attached and main-queue turns drained while window invisible (no fixed yield loops, no ordered window).
        let bridgeAttached = await awaitCond(2) { self.restorationController(in: win) != nil }
        XCTAssertTrue(bridgeAttached, "restoration bridge attached while window invisible")
        await drainMainActorAndQueue()
        win.orderFront(nil) // order front WITHOUT making key window (no didBecomeKeyNotification)
        guard let scroll = findScroll(win.contentView!) else { return XCTFail("no scroll") }
        let restored = await awaitCond(4) {
            abs(scroll.contentView.bounds.origin.y - 300) <= 0.5
                && abs(router.albumDetailState(for: album.id).scrollOffset - 300) <= 0.5
                && (win.firstResponder as? NSView).map { self.rectInContent($0, win).height <= 26.5 } == true
        }
        XCTAssertTrue(restored, "bridge must complete restoration after invisible mount then non-key orderFront; clipY=\(scroll.contentView.bounds.origin.y) routerY=\(router.albumDetailState(for: album.id).scrollOffset)")
    }

    // MARK: - Windowed-only regression tests (run on remote CI / isolated GUI session ONLY, never on interactive desktop)

    private var windowClickSeq = 0
    @discardableResult
    private func sendWindowClick(contentPoint: CGPoint, modifiers: NSEvent.ModifierFlags = [], in win: NSWindow) -> (typeName: String, rect: CGRect)? {
        guard let cv = win.contentView else { XCTFail("no contentView"); return nil }
        let pointInSuper = cv.superview.map { cv.convert(contentPoint, to: $0) } ?? contentPoint
        guard let hit = (cv.superview?.hitTest(pointInSuper)) ?? cv.hitTest(pointInSuper) else {
            XCTFail("no hit view at cvPoint \(contentPoint) superPoint \(pointInSuper)")
            return nil
        }
        let local = cv.convert(contentPoint, to: nil)
        windowClickSeq += 1
        let seq = windowClickSeq
        guard let down = NSEvent.mouseEvent(
            with: .leftMouseDown, location: local, modifierFlags: modifiers,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber,
            context: nil, eventNumber: seq * 2, clickCount: 1, pressure: 1),
              let up = NSEvent.mouseEvent(
                with: .leftMouseUp, location: local, modifierFlags: modifiers,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber,
                context: nil, eventNumber: seq * 2 + 1, clickCount: 1, pressure: 0) else {
            XCTFail("failed to build NSEvent mouse pair")
            return nil
        }
        hit.mouseDown(with: down)
        hit.mouseUp(with: up)
        return (String(describing: type(of: hit)), rectInContent(hit, win))
    }

    @discardableResult
    private func focusViaAnchorFrame(_ target: DetailFocusTarget, in win: NSWindow, router: ResonantRouter, albumID: String) async -> CGRect? {
        guard let ar = anchorFrame(target, in: win) else { return nil }
        let ok = await awaitCond(3) {
            _ = restoreAppKitFocus(in: win, matching: ar)
            guard let fr = win.firstResponder as? NSView else { return false }
            return AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), ar)
                && router.albumDetailState(for: albumID).focusedTarget == target
        }
        return ok ? rectInContent(win.firstResponder as! NSView, win) : nil
    }

    func testWindowedAC5LongENCJKMissingMatrixAtThreeSizes() async throws {
        let sizes = [CGSize(width: 900, height: 600), CGSize(width: 1100, height: 700), CGSize(width: 1440, height: 900)]
        let titles = ["The Unbearable Lightness of Being Awake at 4 A.M. (Deluxe Edition)", "潮汐与灯塔之间的漫长夏天和海边来信"]
        for size in sizes {
            let targetRowIndex = size.width == 1440 ? 3 : size.width == 1100 ? 6 : 5
            for title in titles {
                for kind in ["track", "options"] {
                    let tracks = makeTracks(count: 30, idPrefix: "a01-", zeroPad: true)
                    let album = Album(id: "a01", title: title, albumArtist: "Wayne Holloway", year: 2024, tracks: tracks)
                    let targetID = tracks[targetRowIndex].id // 1440: a01-04 (4th track), 1100: a01-07 (7th track)
                    let missingID = tracks[1].id
                    let router = ResonantRouter(initial: .album(album.id))
                    let (engine, _) = makeEngine()
                    let scrollY: CGFloat = 224
                    let expectedFocus: DetailFocusTarget = kind == "track" ? .track(targetID) : .options(targetID)
                    router.updateAlbumDetailState(for: album.id) { st in
                        st.scrollOffset = scrollY
                        st.focusedTarget = expectedFocus
                    }
                    let win = mount(album, router: router, engine: engine, size: size, trackAvailability: { t in
                        t.id == missingID ? .missing : .available
                    })
                    guard let liveScrollInit = findScroll(win.contentView!) else { XCTFail("no live scroll at mount"); return }
                    let initialReady = await awaitCond(4) {
                        guard let ls = self.findScroll(win.contentView!), let af = self.anchorFrame(expectedFocus, in: win), let fr = win.firstResponder as? NSView else { return false }
                        return abs(ls.contentView.bounds.origin.y - scrollY) <= 0.5
                            && abs(router.albumDetailState(for: album.id).scrollOffset - scrollY) <= 0.5
                            && router.albumDetailState(for: album.id).focusedTarget == expectedFocus
                            && AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), af)
                    }
                    XCTAssertTrue(initialReady, "\(Int(size.width))x\(Int(size.height)) \(title.prefix(6)) \(kind) baseline on live NSScrollView clipY=\(findScroll(win.contentView!)?.contentView.bounds.origin.y ?? -1) initRef=\(liveScrollInit.contentView.bounds.origin.y)")
                    XCTAssertEqual(restorationController(in: win)?.didHitAbortTimeout, false)
                    guard initialReady else { continue }
                    let beforeFrame = rectInContent(win.firstResponder as! NSView, win)
                    let beforeScroll = findScroll(win.contentView!)!.contentView.bounds.origin.y

                    router.go(.artist("Wayne Holloway"))
        let assertVal5 = await awaitCond(3) { if case .artist = router.route { return true }; return false }
        XCTAssertTrue(assertVal5)
                    router.back()

                    let restored = await awaitCond(4) {
                        guard let ls = self.findScroll(win.contentView!), let fr = win.firstResponder as? NSView else { return false }
                        return router.route == .album(album.id)
                            && abs(ls.contentView.bounds.origin.y - beforeScroll) <= 0.5
                            && abs(router.albumDetailState(for: album.id).scrollOffset - beforeScroll) <= 0.5
                            && router.albumDetailState(for: album.id).focusedTarget == expectedFocus
                            && AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), beforeFrame)
                    }
                    let liveAfterY = findScroll(win.contentView!)?.contentView.bounds.origin.y ?? -1
                    XCTAssertTrue(restored, "matrix return \(Int(size.width))x\(Int(size.height)) \(title.prefix(6)) \(kind) target=\(targetID) liveClipY=\(liveAfterY) beforeScroll=\(beforeScroll) routerY=\(router.albumDetailState(for: album.id).scrollOffset)")
                    XCTAssertEqual(liveAfterY, beforeScroll, accuracy: 0.5)
                    XCTAssertEqual(restorationController(in: win)?.didHitAbortTimeout, false)
                }
            }
        }
        // Also verify missing target row itself (options and track) round trip:
        let missingTargetTracks = makeTracks(count: 30, idPrefix: "a01-", zeroPad: true)
        let mAlbum = Album(id: "a01", title: "潮汐与灯塔之间的漫长夏天和海边来信", albumArtist: "Wayne Holloway", year: 2024, tracks: missingTargetTracks)
        for kind in ["track", "options"] {
            let targetID = missingTargetTracks[6].id
            let expectedFocus: DetailFocusTarget = kind == "track" ? .track(targetID) : .options(targetID)
            let router = ResonantRouter(initial: .album(mAlbum.id))
            let (engine, _) = makeEngine()
            router.updateAlbumDetailState(for: mAlbum.id) { st in
                st.scrollOffset = 240
                st.focusedTarget = expectedFocus
            }
            let win = mount(mAlbum, router: router, engine: engine, size: CGSize(width: 1100, height: 700), trackAvailability: { t in
                t.id == targetID ? .missing : .available
            })
            let baseReady = await awaitCond(4) {
                guard let ls = self.findScroll(win.contentView!), let af = self.anchorFrame(expectedFocus, in: win), let fr = win.firstResponder as? NSView else { return false }
                return abs(ls.contentView.bounds.origin.y - 240) <= 0.5
                    && router.albumDetailState(for: mAlbum.id).focusedTarget == expectedFocus
                    && AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), af)
            }
            XCTAssertTrue(baseReady, "missing target baseline focus restored on target anchor frame")
            guard baseReady else { continue }
            let bf = rectInContent(win.firstResponder as! NSView, win)
            let bs = findScroll(win.contentView!)!.contentView.bounds.origin.y
            router.go(.artist("Wayne Holloway"))
        let assertVal6 = await awaitCond(3) { if case .artist = router.route { return true }; return false }
        XCTAssertTrue(assertVal6)
            router.back()
            let restored = await awaitCond(4) {
                guard let ls = self.findScroll(win.contentView!), let fr = win.firstResponder as? NSView else { return false }
                return abs(ls.contentView.bounds.origin.y - bs) <= 0.5
                    && abs(router.albumDetailState(for: mAlbum.id).scrollOffset - bs) <= 0.5
                    && router.albumDetailState(for: mAlbum.id).focusedTarget == expectedFocus
                    && AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), bf)
            }
            XCTAssertTrue(restored, "missing target itself \(kind) exact row/focus/scroll round trip")
        }
    }

    func testWindowedFocusMovedMultiSelectSurviveArtistReturn() async throws {
        let album = makeAlbum(trackCount: 20)
        let optionsRowID = album.tracks[2].id
        let departRowID = album.tracks[5].id
        let router = ResonantRouter(initial: .album(album.id))
        let (engine, player) = makeEngine()
        router.updateAlbumDetailState(for: album.id) { $0.focusedTarget = .options(optionsRowID) }
        let win = mount(album, router: router, engine: engine, size: CGSize(width: 1100, height: 700))
        guard let initialFr = await awaitValue(4, { self.anchorFrame(.options(optionsRowID), in: win) }) else { XCTFail("options anchor missing"); return }
        let initialFocused = await awaitCond(4) {
            guard let fr = win.firstResponder as? NSView else { return false }
            return AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), initialFr)
        }
        XCTAssertTrue(initialFocused, "initial options focus restored")

        // Move focus away from options to another row title.
        let departFrame = await focusViaAnchorFrame(.track(departRowID), in: win, router: router, albumID: album.id)
        XCTAssertNotNil(departFrame, "moved focus to departure row title")
        XCTAssertEqual(router.albumDetailState(for: album.id).focusedTarget, .track(departRowID))

        // Multi-select via real Command-click on two titles (selection only, zero playback, exact set after each click).
        for idx in [1, 3] {
            guard let tRect = anchorFrame(.track(album.tracks[idx].id), in: win) else { XCTFail("title anchor missing for select"); return }
            let clickPt = CGPoint(x: tRect.minX + min(20, tRect.width / 2), y: tRect.midY)
            guard let hitInfo = sendWindowClick(contentPoint: clickPt, modifiers: [.command], in: win) else { return }
            XCTAssertTrue(AlbumFocusTargetLookup.rectsMatch(hitInfo.rect, tRect, tolerance: 0.5),
                          "pointer click hit exact title control frame: hit=\(hitInfo.typeName) rect=\(hitInfo.rect) want \(tRect)")
            let expectedIDs: Set<String> = idx == 1 ? [album.tracks[1].id] : [album.tracks[1].id, album.tracks[3].id]
            let selectedOK = await awaitCond(2) {
                router.albumDetailState(for: album.id).trackInteraction.selectedTrackIDs == expectedIDs
            }
            XCTAssertTrue(selectedOK,
                          "Command-click idx \(idx) accumulates exact selection set \(expectedIDs), got \(router.albumDetailState(for: album.id).trackInteraction.selectedTrackIDs)")
        }
        XCTAssertEqual(player.playCalls, 0, "multi-select clicks never start playback")
        let selectedBefore = router.albumDetailState(for: album.id).trackInteraction.selectedTrackIDs
        XCTAssertEqual(selectedBefore, [album.tracks[1].id, album.tracks[3].id])
        let focusAndScrollStable = await awaitCond(3) {
            guard let t = router.albumDetailState(for: album.id).focusedTarget,
                  let af = self.anchorFrame(t, in: win),
                  let ls = self.findScroll(win.contentView!) else { return false }
            return AlbumFocusTargetLookup.firstResponderMatches(anchorRect: af, in: win)
                && abs(ls.contentView.bounds.origin.y - router.albumDetailState(for: album.id).scrollOffset) <= 0.5
        }
        XCTAssertTrue(focusAndScrollStable, "focus and scroll settled on a stable anchor before departure")
        guard focusAndScrollStable, let actualBeforeTarget = router.albumDetailState(for: album.id).focusedTarget,
              let beforeAnchorFrame = anchorFrame(actualBeforeTarget, in: win),
              let lsBefore = findScroll(win.contentView!) else {
            return XCTFail("no stable departure focus anchor")
        }
        let actualBeforeFrame = beforeAnchorFrame
        let beforeScroll = lsBefore.contentView.bounds.origin.y

        router.go(.artist("Wayne Holloway"))
        let wentArtist = await awaitCond(3) { if case .artist = router.route { return true }; return false }
        XCTAssertTrue(wentArtist)
        router.back()

        let restored = await awaitCond(4) {
            guard let ls = self.findScroll(win.contentView!), let fr = win.firstResponder as? NSView else { return false }
            return router.route == .album(album.id)
                && abs(ls.contentView.bounds.origin.y - beforeScroll) <= 0.5
                && abs(router.albumDetailState(for: album.id).scrollOffset - beforeScroll) <= 0.5
                && router.albumDetailState(for: album.id).focusedTarget == actualBeforeTarget
                && AlbumFocusTargetLookup.firstResponderMatches(anchorRect: actualBeforeFrame, in: win)
                && AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), actualBeforeFrame)
        }
        XCTAssertTrue(restored, "after focus move/multi-select, Artist return restores actual departure focus/frame/scroll within 0.5pt (not stale options); fr=\(String(describing: (win.firstResponder as? NSView).map { self.rectInContent($0, win) })) want=\(actualBeforeFrame) clipY=\(findScroll(win.contentView!)?.contentView.bounds.origin.y ?? -1) wantY=\(beforeScroll)")
        XCTAssertEqual(router.albumDetailState(for: album.id).trackInteraction.selectedTrackIDs, selectedBefore, "multi-select set preserved across return")
        XCTAssertEqual(player.playCalls, 0, "no accidental playback during select/return sequence")
    }

    func testWindowedCompactStickyArtistLinkAnchorFocusAndRoundTrip() async throws {
        let album = makeAlbum(trackCount: 40)
        let router = ResonantRouter(initial: .album(album.id))
        let (engine, _) = makeEngine()
        // Clean initial state (no pre-seeded router scroll): scroll real NSScrollView deep so compact header becomes genuinely visible.
        let win = mount(album, router: router, engine: engine, size: CGSize(width: 1100, height: 700))
        guard let scroll = findScroll(win.contentView!) else { XCTFail("no live NSScrollView"); return }
        let initialReady = await awaitCond(4) { self.rowBodyDocYs(in: win, scroll: scroll).count >= 5 }
        XCTAssertTrue(initialReady, "rows materialized before programmatic deep scroll")

        let deepTarget: CGFloat = 800
        setClipY(deepTarget, in: win)
        // Compact Artist anchor: center lies in top 56pt compact band of visible clip rect, hero anchor center is above visible clip rect,
        // and AlbumFocusTargetLookup.anchor returns this exact compact anchor view instance.
        var compactRectStorage: CGRect?
        var compactDiag = ""
        let compactAnchorReady = await awaitCond(4) {
            guard let cv = win.contentView, let ls = self.findScroll(win.contentView!) else {
                compactDiag = "missing contentView or scrollView"; return false
            }
            let clipYNow = ls.contentView.bounds.origin.y
            guard abs(clipYNow - deepTarget) <= 0.5 else {
                compactDiag = "clipYNow=\(clipYNow) != deepTarget \(deepTarget)"; return false
            }
            let clipRect = ls.contentView.convert(ls.contentView.bounds, to: cv)
            let artists = AlbumFocusTargetLookup.allAnchors(in: cv).filter { $0.target == .artistCredit }
            let artistFrames = artists.map { $0.convert($0.bounds, to: cv) }
            guard let compactA = artists.first(where: {
                let f = $0.convert($0.bounds, to: cv)
                let c = CGPoint(x: f.midX, y: f.midY)
                return f.minY >= clipRect.minY - 2 && c.y <= clipRect.minY + ResonantDetailLayout.compactHeaderHeight + 2
                    && clipRect.contains(c)
            }) else {
                compactDiag = "no compact anchor in compact band; clipRect=\(clipRect) artistFrames=\(artistFrames)"; return false
            }
            // Hero anchor may be lazily unloaded by LazyVStack when far offscreen; if present its center must be outside visible clip rect.
            let noCompetingHeroInsideClip = !artists.contains { a in
                a !== compactA && clipRect.insetBy(dx: -2, dy: -2).contains(CGPoint(x: a.convert(a.bounds, to: cv).midX, y: a.convert(a.bounds, to: cv).midY))
            }
            guard noCompetingHeroInsideClip else {
                compactDiag = "another artist anchor still inside visible clip; artistFrames=\(artistFrames) clipRect=\(clipRect)"; return false
            }
            let picked = AlbumFocusTargetLookup.anchor(for: .artistCredit, in: cv)
            guard picked === compactA else {
                compactDiag = "lookup.anchor returned \(String(describing: picked)) instead of compactA (artists=\(artistFrames))"; return false
            }
            compactRectStorage = compactA.convert(compactA.bounds, to: cv)
            compactDiag = "ok; totalMountedArtistAnchors=\(artists.count) clipRect=\(clipRect) compactFrame=\(compactRectStorage!)"
            return true
        }
        XCTAssertTrue(compactAnchorReady, "deep real scroll collapses header, compact anchor inside compact band, hero anchor offscreen/unloaded and lookup selects compact anchor; diag=\(compactDiag)")
        guard let cRect = compactRectStorage, let ctrl = restorationController(in: win) else {
            return XCTFail("missing compact anchor rect or restoration controller")
        }
        XCTAssertFalse(ctrl.isRestoring, "initial non-seeded restoration not running before user-style deep scroll")

        let frOK = await awaitCond(3) {
            _ = restoreAppKitFocus(in: win, matching: cRect)
            return AlbumFocusTargetLookup.firstResponderMatches(anchorRect: cRect, in: win)
                && router.albumDetailState(for: album.id).focusedTarget == .artistCredit
        }
        XCTAssertTrue(frOK, "focusing compact sticky Artist link persists .artistCredit in router")
        guard frOK, let frNow = win.firstResponder as? NSView else { return }

        // Let scrollOffset snapshot settle to real live clip Y before departure; never allow abort to overwrite it.
        let routerScrollSynced = await awaitCond(2) {
            guard let ls = self.findScroll(win.contentView!) else { return false }
            let liveY = ls.contentView.bounds.origin.y
            return abs(liveY - router.albumDetailState(for: album.id).scrollOffset) <= 0.5 && liveY > 500
        }
        XCTAssertTrue(routerScrollSynced, "router scrollOffset synced to live deep clip offset within 0.5 before navigation")
        guard routerScrollSynced else { return }

        let beforeFrame = rectInContent(frNow, win)
        guard let liveScrollBefore = findScroll(win.contentView!) else { return XCTFail("scroll gone") }
        let beforeScroll = liveScrollBefore.contentView.bounds.origin.y
        XCTAssertGreaterThan(beforeScroll, 500, "baseline is genuinely deep-scrolled")
        XCTAssertTrue(AlbumFocusTargetLookup.rectsMatch(beforeFrame, cRect, tolerance: 0.5),
                      "focused responder frame matches compact Artist anchor within 0.5; fr=\(beforeFrame) anchor=\(cRect)")
        XCTAssertFalse(ctrl.didHitAbortTimeout)

        router.go(.artist(album.albumArtist))
        let wentArtist = await awaitCond(3) { if case .artist = router.route { return true }; return false }
        XCTAssertTrue(wentArtist)
        router.back()

        let restored = await awaitCond(5) {
            guard let ls = self.findScroll(win.contentView!), let fr = win.firstResponder as? NSView else { return false }
            let liveY = ls.contentView.bounds.origin.y
            return router.route == .album(album.id)
                && abs(liveY - beforeScroll) <= 0.5
                && abs(router.albumDetailState(for: album.id).scrollOffset - beforeScroll) <= 0.5
                && router.albumDetailState(for: album.id).focusedTarget == .artistCredit
                && AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), beforeFrame, tolerance: 0.5)
        }
        let afterCtrl = restorationController(in: win)
        XCTAssertEqual(afterCtrl?.didHitAbortTimeout, false, "round-trip restoration committed via verified finish, never abort timeout")
        XCTAssertEqual(afterCtrl?.isRestoring, false, "restoration finished and is no longer pending")
        XCTAssertTrue(restored, "return from Artist restores actual compact Artist focus and deep scroll within 0.5pt; fr=\(String(describing: (win.firstResponder as? NSView).map { self.rectInContent($0, win) })) before=\(beforeFrame) clipY=\(findScroll(win.contentView!)?.contentView.bounds.origin.y ?? -1) wantY=\(beforeScroll) routerY=\(router.albumDetailState(for: album.id).scrollOffset)")
    }

    func testWindowedPendingTitlePointerClickDefersAndSupersededIntentNeverHijacks() async throws {
        let album = makeAlbum(trackCount: 12)
        let tA = album.tracks[1], tB = album.tracks[2], tC = album.tracks[6]
        let rec = AvailabilityRecorder(gatedIDs: [tA.id, tB.id])
        let router = ResonantRouter(initial: .album(album.id))
        let (engine, players) = makeTrackingEngine()
        let win = mount(album, router: router, engine: engine, size: CGSize(width: 1100, height: 700), trackAvailability: { t in
            await rec.check(t)
        })
        let checksStarted = await awaitCond(3) { rec.started().contains(tA.id) && rec.started().contains(tB.id) }
        XCTAssertTrue(checksStarted)
        let aVisible = await awaitCond(3) {
            guard let ls = self.findScroll(win.contentView!), let cv = win.contentView,
                  let r = self.anchorFrame(.track(tA.id), in: win) else { return false }
            let clipRect = ls.contentView.convert(ls.contentView.bounds, to: cv)
            return clipRect.contains(CGPoint(x: r.midX, y: r.midY))
        }
        guard aVisible, let tARect = anchorFrame(.track(tA.id), in: win) else {
            return XCTFail("tA anchor rect not visible inside live clip rect before click")
        }

        // Real hit-tested pointer click on title A while pending:
        let ptA = CGPoint(x: tARect.minX + min(16, tARect.width / 2), y: tARect.midY)
        guard let hitA = sendWindowClick(contentPoint: ptA, in: win) else { return }
        XCTAssertTrue(hitA.typeName == "TrackRowPointerNSView" || AlbumFocusTargetLookup.rectsMatch(hitA.rect, tARect, tolerance: 0.5),
                      "click physically hit title pointer/control view: type=\(hitA.typeName) rect=\(hitA.rect) anchor=\(tARect)")
        let focusedA = await awaitCond(2) {
            AlbumFocusTargetLookup.firstResponderMatches(anchorRect: tARect, in: win)
        }
        XCTAssertTrue(focusedA, "title pointer click focused row A title control; responder=\(String(describing: (win.firstResponder as? NSView).map { self.rectInContent($0, win) })) want=\(tARect)")
        XCTAssertEqual(trackStartCount(players, track: tA), 0, "pending title click never plays immediately")
        XCTAssertEqual(engine.currentItem?.id == tA.id, false)

        rec.resolve(tA.id, to: .available)
        let aPlayed = await awaitCond(3) { self.trackStartCount(players, track: tA) == 1 && engine.currentItem?.id == tA.id }
        XCTAssertTrue(aPlayed, "pending title pointer click must defer intent and play once on .available; A track starts=\(trackStartCount(players, track: tA)) current=\(String(describing: engine.currentItem?.id))")
        XCTAssertFalse(engine.queue.map(\.id).contains(tB.id), "still-pending B never placed into active queue prematurely")

        // Superseded pending intent: pending B via Return (full keyDown+keyUp) -> play available C via real title pointer click -> late resolve B must not hijack.
        let assertVal7 = await focusViaAnchorFrame(.track(tB.id), in: win, router: router, albumID: album.id)
        XCTAssertNotNil(assertVal7)
        sendKeyToApp(win, type: .keyDown, keyCode: 36, chars: "\r")
        sendKeyToApp(win, type: .keyUp, keyCode: 36, chars: "\r")
        let bPlayedImmediately = await awaitCond(0.15) { engine.currentItem?.id == tB.id || self.trackStartCount(players, track: tB) > 0 }
        XCTAssertFalse(bPlayedImmediately, "pending B Return does not play immediately")

        // tC is track index 6 (7th row) which sits below the fold at scroll 0; scroll real NSScrollView down and click inside visible clip.
        setClipY(320, in: win)
        let cVisible = await awaitCond(4) {
            guard let ls = self.findScroll(win.contentView!), let cv = win.contentView,
                  let r = self.anchorFrame(.track(tC.id), in: win) else { return false }
            let clipRect = ls.contentView.convert(ls.contentView.bounds, to: cv)
            let cPt = CGPoint(x: r.minX + min(16, r.width / 2), y: r.midY)
            return clipRect.contains(cPt) && cv.bounds.contains(cPt)
        }
        guard cVisible, let tCRect = anchorFrame(.track(tC.id), in: win) else { return XCTFail("tC anchor rect not visible inside live clip rect before click") }
        let ptC = CGPoint(x: tCRect.minX + min(16, tCRect.width / 2), y: tCRect.midY)
        guard let hitC = sendWindowClick(contentPoint: ptC, in: win) else { return }
        XCTAssertTrue(hitC.typeName == "TrackRowPointerNSView" || AlbumFocusTargetLookup.rectsMatch(hitC.rect, tCRect, tolerance: 0.5),
                      "click C hit title pointer/control view: \(hitC.typeName) \(hitC.rect)")
        let cPlayed = await awaitCond(3) { engine.currentItem?.id == tC.id && self.trackStartCount(players, track: tC) >= 1 }
        XCTAssertTrue(cPlayed, "available track C started from real title pointer click")

        rec.resolve(tB.id, to: .available)
        let hijacked = await awaitCond(0.4) { engine.currentItem?.id == tB.id || self.trackStartCount(players, track: tB) > 0 }
        XCTAssertFalse(hijacked, "late availability resolution of superseded pending track B must never hijack playback of C")
        XCTAssertEqual(engine.currentItem?.id, tC.id)
        XCTAssertEqual(trackStartCount(players, track: tB), 0, "superseded B never started playback")
    }
}
