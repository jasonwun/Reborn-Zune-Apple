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
                    guard router.route == .album(album.id),
                          abs(scroll.contentView.bounds.origin.y - scrollY) <= 0.5,
                          abs(router.albumDetailState(for: album.id).scrollOffset - scrollY) <= 0.5,
                          router.albumDetailState(for: album.id).focusedTarget == expectedFocus,
                          let fr = win.firstResponder as? NSView else { return false }
                    return AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), beforeFrame)
                }
                XCTAssertEqual(restorationController(in: win)?.didHitAbortTimeout, false, "restoration finished by readiness events, never by abort guard")
                XCTAssertTrue(restored, "\(Int(size.width))x\(Int(size.height)) \(kind) exact round-trip failed: clipY=\(scroll.contentView.bounds.origin.y) (want \(scrollY)), routerY=\(router.albumDetailState(for: album.id).scrollOffset), fr=\(String(describing: (win.firstResponder as? NSView).map { self.rectInContent($0, win) })) (want \(beforeFrame))")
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
                guard let fr = win.firstResponder as? NSView else { return false }
                return router.route == .album(album.id)
                    && abs(scroll.contentView.bounds.origin.y - beforeScroll) <= 0.5
                    && abs(router.albumDetailState(for: album.id).scrollOffset - beforeScroll) <= 0.5
                    && router.albumDetailState(for: album.id).focusedTarget == expectedFocus
                    && AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), beforeFrame)
            }
            XCTAssertTrue(restored, "1100 bottom-clamped a01-07 \(kind) exact restore failed: clipY=\(scroll.contentView.bounds.origin.y) before=\(beforeScroll) routerY=\(router.albumDetailState(for: album.id).scrollOffset) fr=\(String(describing: (win.firstResponder as? NSView).map { self.rectInContent($0, win) })) before=\(beforeFrame)")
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
        RunLoop.current.run(until: Date().addingTimeInterval(0.02))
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
        XCTAssertEqual(model.playableTracks(from: tracks).map(\.id), tracks.dropFirst().map(\.id))

        let d1 = model.playDecision(for: tracks[2].id, tracks: tracks)
        XCTAssertEqual(d1, .deferUntilAvailable)
        XCTAssertEqual(model.pendingPlayTrackID, tracks[2].id)
        let resolvedMissing = model.applyResolved(trackID: tracks[2].id, value: .missing, tracks: tracks)
        XCTAssertNil(resolvedMissing, "resolving pending intent as missing must not start playback of missing track")
        XCTAssertNil(model.pendingPlayTrackID)
        XCTAssertEqual(model.playDecision(for: tracks[2].id, tracks: tracks), .doNotPlay, "confirmed missing track never starts playback")

        let d2 = model.playDecision(for: tracks[4].id, tracks: tracks)
        XCTAssertEqual(d2, .deferUntilAvailable)
        let start = model.applyResolved(trackID: tracks[4].id, value: .available, tracks: tracks)
        XCTAssertNotNil(start)
        let expectedQueue = tracks.filter { $0.id != tracks[0].id && $0.id != tracks[2].id }
        XCTAssertEqual(start?.queue.map(\.id), expectedQueue.map(\.id))
        XCTAssertEqual(start?.startIndex, 2, "startIndex is index of requested track inside missing-filtered queue excluding both confirmed-missing tracks")
        XCTAssertNil(model.pendingPlayTrackID)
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


    func testEscapeMonitorOnlyRespondsToKeyEventsInOwnWindow() throws {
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
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))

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
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        XCTAssertEqual(firstEscCount, 0, "Escape sent to window 2 must not trigger window 1's Escape monitor")

        w1.makeKey()
        sendEsc(to: w1)
        XCTAssertTrue(awaitCond(1.5) { firstEscCount == 1 })
        XCTAssertEqual(secondEscCount, 1)
    }

    func testUserClickDuringInitialRestorationStopsLaterScrollOverride() throws {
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
        RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        if let down = NSEvent.mouseEvent(
            with: .leftMouseDown, location: NSPoint(x: 700, y: 18), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber,
            context: nil, eventNumber: 42, clickCount: 1, pressure: 1) {
            NSApp.sendEvent(down)
        }
        // User scrolls to a new position afterwards; must never snap back to 900.
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        setClipY(333, in: win)
        let settledToUser = awaitCond(2) {
            abs(scroll.contentView.bounds.origin.y - 333) <= 0.5
                && abs(router.albumDetailState(for: album.id).scrollOffset - 333) <= 0.5
        }
        XCTAssertTrue(settledToUser, "user scroll after interruption must persist; clipY=\(scroll.contentView.bounds.origin.y) routerY=\(router.albumDetailState(for: album.id).scrollOffset)")
        for _ in 0..<12 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTAssertEqual(scroll.contentView.bounds.origin.y, 333, accuracy: 0.5, "user scroll position must not be snapped back after restoration window")
        XCTAssertEqual(router.albumDetailState(for: album.id).scrollOffset, 333, accuracy: 0.5)
    }

    func testAvailabilityLoaderCancelDropsLateInFlightResults() throws {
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
        for _ in 0..<8 { RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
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

    func testRestorationBridgeSurvivesInvisibleMountThenNonKeyOrderFront() throws {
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
        RunLoop.current.run(until: Date().addingTimeInterval(0.08))
        win.orderFront(nil) // order front WITHOUT making key window (no didBecomeKeyNotification)
        guard let scroll = findScroll(win.contentView!) else { return XCTFail("no scroll") }
        let restored = awaitCond(4) {
            abs(scroll.contentView.bounds.origin.y - 300) <= 0.5
                && abs(router.albumDetailState(for: album.id).scrollOffset - 300) <= 0.5
                && (win.firstResponder as? NSView).map { self.rectInContent($0, win).height <= 26.5 } == true
        }
        XCTAssertTrue(restored, "bridge must complete restoration after invisible mount then non-key orderFront; clipY=\(scroll.contentView.bounds.origin.y) routerY=\(router.albumDetailState(for: album.id).scrollOffset)")
    }
}
