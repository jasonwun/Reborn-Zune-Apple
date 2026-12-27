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
        func replaceItems(with urls: [URL]) {}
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

    private func awaitCond(_ timeout: TimeInterval = 3, _ predicate: () -> Bool) -> Bool {
        if predicate() { return true }
        let deadline = Date(timeIntervalSinceNow: timeout)
        while Date() < deadline {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.005))
            if predicate() { return true }
        }
        return predicate()
    }

    private func awaitValue<T>(_ timeout: TimeInterval, _ body: () -> T?) -> T? {
        if let v = body() { return v }
        let deadline = Date(timeIntervalSinceNow: timeout)
        while Date() < deadline {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.005))
            if let v = body() { return v }
        }
        return body()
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

    private func rowZeroDocY(in win: NSWindow, scroll: NSScrollView) -> CGFloat? {
        let saved = scroll.contentView.bounds.origin.y
        setClipY(0, in: win)
        guard (awaitCond(2.5) { abs(scroll.contentView.bounds.origin.y) <= 0.5 && self.rowBodyDocYs(in: win, scroll: scroll).count >= 3 }) else { return nil }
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

    func testAlbumRoundTripExactClipFocusAndRouterRestorationAcrossSpecSizes() throws {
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
                _ = awaitCond(3) { self.rowBodyDocYs(in: win, scroll: scroll).count >= 3 }
                guard let r0 = rowZeroDocY(in: win, scroll: scroll) else {
                    XCTFail("row0 docY unavailable"); continue
                }

                let initialReady = awaitCond(4) {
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
                XCTAssertTrue(awaitCond { if case .artist = router.route { return true }; return false })
                router.back()

                let restored = awaitCond(4) {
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

    func testRoundTripAt1100RestoresBottomClampedA01_07Row() throws {
        let size = CGSize(width: 1100, height: 700)
        let probeTracks = makeTracks(count: 20, idPrefix: "a01-", zeroPad: true)
        let probeRouter = ResonantRouter(initial: .album("a01"))
        let (probeEngine, _) = makeEngine()
        let probeAlbum = Album(id: "a01", title: "Long Island City", albumArtist: "Wayne Holloway", year: 2024, tracks: probeTracks)
        let probeWin = mount(probeAlbum, router: probeRouter, engine: probeEngine, size: size)
        guard let probeScroll = findScroll(probeWin.contentView!), let probeR0 = rowZeroDocY(in: probeWin, scroll: probeScroll) else {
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
            let settled = awaitCond(3) {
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
            XCTAssertTrue(awaitCond { if case .artist = router.route { return true }; return false })
            router.back()

            let restored = awaitCond(4) {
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

    func testClipPerturbationDuringInitialRestoreConvergesToSavedOffset() throws {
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
        let converged = awaitCond(3) {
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

    func testBlurFromOptionsToShufflePersistsShuffleAndBlurToChromeClearsStaleTarget() throws {
        for destination in ["shuffle", "chrome"] {
            let album = makeAlbum()
            let router = ResonantRouter(initial: .album(album.id))
            let (engine, _) = makeEngine()
            let oid = album.tracks[2].id
            router.updateAlbumDetailState(for: album.id) { $0.focusedTarget = .options(oid) }
            let win = mount(album, router: router, engine: engine, size: CGSize(width: 1100, height: 700))
            XCTAssertTrue(awaitCond(3) {
                guard let fr = win.firstResponder as? NSView, let af = self.anchorFrame(.options(oid), in: win) else { return false }
                return AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), af)
                    && router.albumDetailState(for: album.id).focusedTarget == .options(oid)
            }, "initial options focus restored to anchor frame")

            if destination == "shuffle" {
                let actions = headerActionKVPs(in: win)
                guard actions.count >= 2 else { return XCTFail("expected header action KVPs, got \(actions.count)") }
                win.makeFirstResponder(actions[1])
                let persistedShuffle = awaitCond(2) { router.albumDetailState(for: album.id).focusedTarget == .shuffle }
                XCTAssertTrue(persistedShuffle, "moving focus from options to Shuffle must persist .shuffle instead of stale .options; got \(String(describing: router.albumDetailState(for: album.id).focusedTarget))")
            } else {
                let chrome = kvps(in: win).first { c in
                    let r = self.rectInContent(c, win)
                    return r.height == 28 && r.minY < 140
                }
                guard let chrome else { return XCTFail("no chrome control kvp") }
                win.makeFirstResponder(chrome)
                let cleared = awaitCond(2) { router.albumDetailState(for: album.id).focusedTarget == nil }
                XCTAssertTrue(cleared, "moving focus from options to chrome must clear stale focusedTarget, got \(String(describing: router.albumDetailState(for: album.id).focusedTarget))")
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

    func testAvailabilityChecksAreConcurrentSoSlowTrackDoesNotBlockLaterTracks() throws {
        let album = makeAlbum(trackCount: 12)
        let slowID = album.tracks[0].id
        let rec = AvailabilityRecorder(gatedIDs: [slowID])
        let router = ResonantRouter(initial: .album(album.id))
        let (engine, _) = makeEngine()
        _ = mount(album, router: router, engine: engine, size: CGSize(width: 1100, height: 700), trackAvailability: { t in
            await rec.check(t)
        })
        let allStarted = awaitCond(2.5) { Set(rec.started()).count == album.tracks.count }
        XCTAssertTrue(allStarted, "all track availability checks must start without waiting for slow track 0; started count=\(rec.started().count)")
        rec.resolve(slowID, to: .missing)
    }

    func testPendingTrackReturnDefersUntilAvailableAndPlaysOnce() throws {
        let album = makeAlbum(trackCount: 12)
        let t1 = album.tracks[1]
        let rec = AvailabilityRecorder(gatedIDs: [t1.id])
        let router = ResonantRouter(initial: .album(album.id))
        let (engine, player) = makeEngine()
        let win = mount(album, router: router, engine: engine, size: CGSize(width: 1100, height: 700), trackAvailability: { t in
            await rec.check(t)
        })
        guard let scroll = findScroll(win.contentView!) else { return XCTFail("no scroll") }
        XCTAssertTrue(awaitCond(2.5) { rec.started().contains(t1.id) && self.rowBodyDocYs(in: win, scroll: scroll).count >= 4 })
        guard let r0 = rowZeroDocY(in: win, scroll: scroll),
              let t1KVP = awaitValue(2, { self.rowControlKVP(rowIndex: 1, options: false, row0DocY: r0, in: win) }) else {
            return XCTFail("no t1 kvp")
        }
        win.makeFirstResponder(t1KVP)
        XCTAssertTrue(awaitCond(2) { router.albumDetailState(for: album.id).focusedTarget == .track(t1.id) })
        sendKeyToApp(win, type: .keyDown, keyCode: 36, chars: "\r")
        sendKeyToApp(win, type: .keyUp, keyCode: 36, chars: "\r")
        XCTAssertEqual(player.playCalls, 0, "pending track must not start playback before availability resolves")

        rec.resolve(t1.id, to: .available)
        let playedAvailable = awaitCond(3) { player.playCalls == 1 && engine.currentItem?.id == t1.id }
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
        await Task.yield()
        await Task.yield()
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
        for _ in 0..<30 { await Task.yield() }

        func sendEsc(to w: NSWindow) {
            let ev = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: w.windowNumber, context: nil, characters: "\u{1b}",
                charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)!
            NSApp.sendEvent(ev)
        }
        w2.makeKey()
        sendEsc(to: w2)
        XCTAssertTrue(awaitCond(1.5) { secondEscCount == 1 })
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(firstEscCount, 0, "Escape sent to window 2 must not trigger window 1's Escape monitor")

        w1.makeKey()
        sendEsc(to: w1)
        XCTAssertTrue(awaitCond(1.5) { firstEscCount == 1 })
        XCTAssertEqual(secondEscCount, 1)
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
        for _ in 0..<4 { await Task.yield() }
        if let down = NSEvent.mouseEvent(
            with: .leftMouseDown, location: NSPoint(x: 700, y: 18), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber,
            context: nil, eventNumber: 42, clickCount: 1, pressure: 1) {
            NSApp.sendEvent(down)
        }
        // User scrolls to a new position afterwards; must never snap back to 900.
        for _ in 0..<4 { await Task.yield() }
        setClipY(333, in: win)
        let settledToUser = awaitCond(2) {
            abs(scroll.contentView.bounds.origin.y - 333) <= 0.5
                && abs(router.albumDetailState(for: album.id).scrollOffset - 333) <= 0.5
        }
        XCTAssertTrue(settledToUser, "user scroll after interruption must persist; clipY=\(scroll.contentView.bounds.origin.y) routerY=\(router.albumDetailState(for: album.id).scrollOffset)")
        for _ in 0..<60 { await Task.yield() }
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
        XCTAssertTrue(awaitCond(2) { rec.started().contains(t0.id) })
        loader.cancel()
        rec.resolve(t0.id, to: .available)
        for _ in 0..<80 { await Task.yield() }
        XCTAssertFalse(applied.contains(t0.id), "cancelled availability load must not apply a late result from a gated track; applied=\(applied)")
    }

    func testRestorationNeverStealsFocusBackBetweenExplicitSteps() throws {
        let album = makeAlbum()
        let targetID = album.tracks[1].id
        let router = ResonantRouter(initial: .album(album.id))
        let (engine, _) = makeEngine()
        let win = mount(album, router: router, engine: engine, size: CGSize(width: 1100, height: 700))
        guard let scroll = findScroll(win.contentView!), let content = win.contentView else { return XCTFail("no scroll/content") }
        XCTAssertTrue(awaitCond(2.5) { self.anchorFrame(.track(targetID), in: win) != nil })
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

    func testRestorationControllerStepRequestsFollowUpWhileTargetNotYetReached() throws {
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
        let converged = awaitCond(4) {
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
        // Not ordered in yet: run loop turns pass while window invisible.
        for _ in 0..<30 { await Task.yield() }
        win.orderFront(nil) // order front WITHOUT making key window (no didBecomeKeyNotification)
        guard let scroll = findScroll(win.contentView!) else { return XCTFail("no scroll") }
        let restored = awaitCond(4) {
            abs(scroll.contentView.bounds.origin.y - 300) <= 0.5
                && abs(router.albumDetailState(for: album.id).scrollOffset - 300) <= 0.5
                && (win.firstResponder as? NSView).map { self.rectInContent($0, win).height <= 26.5 } == true
        }
        XCTAssertTrue(restored, "bridge must complete restoration after invisible mount then non-key orderFront; clipY=\(scroll.contentView.bounds.origin.y) routerY=\(router.albumDetailState(for: album.id).scrollOffset)")
    }

    // MARK: - Windowed-only regression tests (run on remote CI / isolated GUI session ONLY, never on interactive desktop)

    private var windowClickSeq = 0
    private func sendWindowClick(contentPoint: CGPoint, modifiers: NSEvent.ModifierFlags = [], in win: NSWindow) {
        guard let cv = win.contentView else { return }
        let local = cv.convert(contentPoint, to: nil)
        windowClickSeq += 1
        let seq = windowClickSeq
        if let down = NSEvent.mouseEvent(
            with: .leftMouseDown, location: local, modifierFlags: modifiers,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber,
            context: nil, eventNumber: seq * 2, clickCount: 1, pressure: 1) {
            win.sendEvent(down)
        }
        if let up = NSEvent.mouseEvent(
            with: .leftMouseUp, location: local, modifierFlags: modifiers,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber,
            context: nil, eventNumber: seq * 2 + 1, clickCount: 1, pressure: 0) {
            win.sendEvent(up)
        }
    }

    @discardableResult
    private func focusViaAnchorFrame(_ target: DetailFocusTarget, in win: NSWindow, router: ResonantRouter, albumID: String) -> CGRect? {
        guard let ar = anchorFrame(target, in: win) else { return nil }
        let ok = awaitCond(3) {
            _ = restoreAppKitFocus(in: win, matching: ar)
            guard let fr = win.firstResponder as? NSView else { return false }
            return AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), ar)
                && router.albumDetailState(for: albumID).focusedTarget == target
        }
        return ok ? rectInContent(win.firstResponder as! NSView, win) : nil
    }

    func testWindowedAC5LongENCJKMissingMatrixAtThreeSizes() throws {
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
                    let initialReady = awaitCond(4) {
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
                    XCTAssertTrue(awaitCond(3) { if case .artist = router.route { return true }; return false })
                    router.back()

                    let restored = awaitCond(4) {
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
            let baseReady = awaitCond(4) {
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
            XCTAssertTrue(awaitCond(3) { if case .artist = router.route { return true }; return false })
            router.back()
            let restored = awaitCond(4) {
                guard let ls = self.findScroll(win.contentView!), let fr = win.firstResponder as? NSView else { return false }
                return abs(ls.contentView.bounds.origin.y - bs) <= 0.5
                    && abs(router.albumDetailState(for: mAlbum.id).scrollOffset - bs) <= 0.5
                    && router.albumDetailState(for: mAlbum.id).focusedTarget == expectedFocus
                    && AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), bf)
            }
            XCTAssertTrue(restored, "missing target itself \(kind) exact row/focus/scroll round trip")
        }
    }

    func testWindowedFocusMovedMultiSelectSurviveArtistReturn() throws {
        let album = makeAlbum(trackCount: 20)
        let optionsRowID = album.tracks[2].id
        let departRowID = album.tracks[5].id
        let router = ResonantRouter(initial: .album(album.id))
        let (engine, player) = makeEngine()
        router.updateAlbumDetailState(for: album.id) { $0.focusedTarget = .options(optionsRowID) }
        let win = mount(album, router: router, engine: engine, size: CGSize(width: 1100, height: 700))
        guard let initialFr = awaitValue(4, { self.anchorFrame(.options(optionsRowID), in: win) }) else { XCTFail("options anchor missing"); return }
        XCTAssertTrue(awaitCond(4) {
            guard let fr = win.firstResponder as? NSView else { return false }
            return AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), initialFr)
        }, "initial options focus restored")

        // 移焦: move focus away from options to another row title.
        let departFrame = focusViaAnchorFrame(.track(departRowID), in: win, router: router, albumID: album.id)
        XCTAssertNotNil(departFrame, "moved focus to departure row title")
        XCTAssertEqual(router.albumDetailState(for: album.id).focusedTarget, .track(departRowID))

        // Multi-select via real Command-click on two titles (selection only, zero playback).
        for idx in [1, 3] {
            guard let tRect = anchorFrame(.track(album.tracks[idx].id), in: win) else { XCTFail("title anchor missing for select"); continue }
            sendWindowClick(contentPoint: CGPoint(x: tRect.minX + min(20, tRect.width / 2), y: tRect.midY), modifiers: [.command], in: win)
            let expectedCount = idx == 1 ? 1 : 2
            XCTAssertTrue(awaitCond(2) { router.albumDetailState(for: album.id).trackInteraction.selectedTrackIDs.count == expectedCount },
                          "modifier click selection count \(expectedCount), got \(router.albumDetailState(for: album.id).trackInteraction.selectedTrackIDs)")
        }
        XCTAssertEqual(player.playCalls, 0, "multi-select clicks never start playback")
        let selectedBefore = router.albumDetailState(for: album.id).trackInteraction.selectedTrackIDs
        XCTAssertEqual(selectedBefore, [album.tracks[1].id, album.tracks[3].id])
        // Focus is still depart row title after modifier clicks (selection focus tracking in select() sets focus to clicked row — capture actual before departure).
        guard let frBefore = win.firstResponder as? NSView else { XCTFail("no responder before departure"); return }
        let actualBeforeFrame = rectInContent(frBefore, win)
        let actualBeforeTarget = router.albumDetailState(for: album.id).focusedTarget
        let beforeScroll = findScroll(win.contentView!)!.contentView.bounds.origin.y

        router.go(.artist("Wayne Holloway"))
        XCTAssertTrue(awaitCond(3) { if case .artist = router.route { return true }; return false })
        router.back()

        let restored = awaitCond(4) {
            guard let ls = self.findScroll(win.contentView!), let fr = win.firstResponder as? NSView else { return false }
            return router.route == .album(album.id)
                && abs(ls.contentView.bounds.origin.y - beforeScroll) <= 0.5
                && router.albumDetailState(for: album.id).focusedTarget == actualBeforeTarget
                && AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), actualBeforeFrame)
        }
        XCTAssertTrue(restored, "after 移焦/multi-select, Artist return restores actual departure focus/frame/scroll (not stale options)")
        XCTAssertEqual(router.albumDetailState(for: album.id).trackInteraction.selectedTrackIDs, selectedBefore, "multi-select set preserved across return")
        XCTAssertEqual(player.playCalls, 0, "no accidental playback during select/return sequence")
    }

    func testWindowedCompactStickyArtistLinkAnchorFocusAndRoundTrip() throws {
        let album = makeAlbum(trackCount: 30)
        let router = ResonantRouter(initial: .album(album.id))
        let (engine, _) = makeEngine()
        router.updateAlbumDetailState(for: album.id) { $0.scrollOffset = 900 }
        let win = mount(album, router: router, engine: engine, size: CGSize(width: 1100, height: 700))
        // Compact anchor visible once deep scroll collapses header.
        let compactAnchorReady = awaitCond(4) {
            guard let cv = win.contentView else { return false }
            let artists = AlbumFocusTargetLookup.allAnchors(in: cv).filter { $0.target == .artistCredit }
            guard artists.count >= 2, let pick = self.anchorFrame(.artistCredit, in: win) else { return false }
            // Visible clip bounds in content coordinates:
            guard let ls = self.findScroll(win.contentView!) else { return false }
            let clipRect = ls.contentView.convert(ls.contentView.bounds, to: cv)
            return clipRect.insetBy(dx: -2, dy: -2).contains(CGPoint(x: pick.midX, y: pick.midY)) && pick.height <= 40
        }
        XCTAssertTrue(compactAnchorReady, "sticky compact Artist link anchor exists alongside hero anchor and lies inside visible viewport band")
        guard let cRect = anchorFrame(.artistCredit, in: win) else { return }
        win.makeKeyAndOrderFront(nil)
        let frOK = awaitCond(3) {
            _ = restoreAppKitFocus(in: win, matching: cRect)
            guard let fr = win.firstResponder as? NSView else { return false }
            return AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), cRect)
                && router.albumDetailState(for: album.id).focusedTarget == .artistCredit
        }
        XCTAssertTrue(frOK, "focusing compact sticky Artist link persists .artistCredit in router (not nil); routerFocus=\(String(describing: router.albumDetailState(for: album.id).focusedTarget))")
        guard frOK else { return }
        let beforeFrame = rectInContent(win.firstResponder as! NSView, win)
        let beforeScroll = findScroll(win.contentView!)!.contentView.bounds.origin.y
        XCTAssertGreaterThan(beforeScroll, 500, "baseline is genuinely deep-scrolled")

        router.go(.artist(album.albumArtist))
        XCTAssertTrue(awaitCond(3) { if case .artist = router.route { return true }; return false })
        router.back()

        let restored = awaitCond(4) {
            guard let ls = self.findScroll(win.contentView!), let fr = win.firstResponder as? NSView else { return false }
            return router.route == .album(album.id)
                && abs(ls.contentView.bounds.origin.y - beforeScroll) <= 0.5
                && abs(router.albumDetailState(for: album.id).scrollOffset - beforeScroll) <= 0.5
                && router.albumDetailState(for: album.id).focusedTarget == .artistCredit
                && AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), beforeFrame)
        }
        XCTAssertTrue(restored, "return from Artist restores focus to compact sticky Artist link and exact deep scroll; fr=\(String(describing: (win.firstResponder as? NSView).map { self.rectInContent($0, win) })) before=\(beforeFrame)")
    }

    func testWindowedPendingTitlePointerClickDefersAndSupersededIntentNeverHijacks() throws {
        let album = makeAlbum(trackCount: 12)
        let tA = album.tracks[1], tB = album.tracks[2], tC = album.tracks[6]
        let rec = AvailabilityRecorder(gatedIDs: [tA.id, tB.id])
        let router = ResonantRouter(initial: .album(album.id))
        let (engine, player) = makeEngine()
        let win = mount(album, router: router, engine: engine, size: CGSize(width: 1100, height: 700), trackAvailability: { t in
            await rec.check(t)
        })
        XCTAssertTrue(awaitCond(3) { rec.started().contains(tA.id) && rec.started().contains(tB.id) })
        XCTAssertTrue(awaitCond(3) { self.anchorFrame(.track(tA.id), in: win) != nil })

        // Pending title pointer click: same defer-and-play semantics as Return (must not play while pending).
        guard let tARect = anchorFrame(.track(tA.id), in: win) else { return XCTFail("no tA anchor rect") }
        sendWindowClick(contentPoint: CGPoint(x: tARect.midX, y: tARect.midY), in: win)
        XCTAssertTrue(awaitCond(2) {
            (win.firstResponder as? NSView).map {
                AlbumFocusTargetLookup.rectsMatch(self.rectInContent($0, win), tARect)
            } == true
        }, "title pointer click focused row A title before availability resolves")
        XCTAssertEqual(player.playCalls, 0, "pending title click never plays immediately")
        rec.resolve(tA.id, to: .available)
        let aPlayed = awaitCond(3) { player.playCalls == 1 && engine.currentItem?.id == tA.id }
        XCTAssertTrue(aPlayed, "pending title pointer click must defer intent and play once on .available (parity with Return/double-click); playCalls=\(player.playCalls)")

        // Superseded pending intent: pending B via Return -> play available C -> late resolve B must not hijack.
        let beforeB = player.playCalls
        XCTAssertNotNil(focusViaAnchorFrame(.track(tB.id), in: win, router: router, albumID: album.id))
        sendKeyToApp(win, type: .keyDown, keyCode: 36, chars: "\r")
        sendKeyToApp(win, type: .keyUp, keyCode: 36, chars: "\r")
        XCTAssertFalse(awaitCond(0.15) { player.playCalls > beforeB }, "pending B Return does not play immediately")

        // Start available C via real title pointer click:
        guard let tCRect = awaitValue(3, { self.anchorFrame(.track(tC.id), in: win) }) else { return XCTFail("no tC anchor") }
        sendWindowClick(contentPoint: CGPoint(x: tCRect.midX, y: tCRect.midY), in: win)
        let cPlayed = awaitCond(3) { player.playCalls == beforeB + 1 && engine.currentItem?.id == tC.id }
        XCTAssertTrue(cPlayed, "available track C started from title pointer click")

        rec.resolve(tB.id, to: .available)
        let hijacked = awaitCond(0.4) { player.playCalls > beforeB + 1 || engine.currentItem?.id == tB.id }
        XCTAssertFalse(hijacked, "late availability resolution of superseded pending track B must never hijack playback of C")
        XCTAssertEqual(engine.currentItem?.id, tC.id)
        XCTAssertEqual(player.playCalls, beforeB + 1)
    }
}
