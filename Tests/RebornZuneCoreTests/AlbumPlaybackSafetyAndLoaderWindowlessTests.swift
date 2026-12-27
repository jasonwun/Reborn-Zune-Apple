import AppKit
import XCTest
@testable import RebornZuneCore

/// Pure windowless unit tests ONLY: never order a window on screen, never inject events,
/// never activate applications, never move the pointer. Safe to run on an interactive desktop.
@MainActor
final class AlbumPlaybackSafetyAndLoaderWindowlessTests: XCTestCase {
    private final class SilentPlayer: QueuePlayer {
        var volume: Double = 1
        var currentTime: TimeInterval = 0
        var onTimeUpdate: ((TimeInterval, TimeInterval?) -> Void)?
        var onPlaybackStatusChange: ((QueuePlaybackStatus) -> Void)?
        var onItemEnd: (() -> Void)?
        var playCalls = 0
        var replacedPaths: [[String]] = []
        func replaceItems(with urls: [URL]) { replacedPaths.append(urls.map(\.path)) }
        func play() { playCalls += 1 }
        func pause() {}
        func seek(to seconds: TimeInterval) {}
        func invalidate() {}
    }

    private final class SilentCenter: NowPlayingCentering {
        func registerCommands(_ handlers: RemoteCommandHandlers) {}
        func update(item: Music?, currentTime: TimeInterval, duration: TimeInterval, rate: Double) {}
    }

    private func makeTracks(_ count: Int) -> [Music] {
        (0..<count).map { i in
            Music(id: "w\(i)", url: URL(fileURLWithPath: "/virtual/track-\(i).m4a"), title: "Track \(i)",
                  artist: "Artist", albumArtist: "Artist", albumTitle: "Windowless", year: nil,
                  trackNumber: i + 1, discNumber: 1, duration: 100, artworkData: nil)
        }
    }

    private func makeEngine() -> (PlaybackEngine, SilentPlayer) {
        let p = SilentPlayer()
        return (PlaybackEngine(playerFactory: { p }, timeSource: { 0 }, nowPlaying: SilentCenter()), p)
    }

    private func gateAsync(_ body: @escaping @MainActor () async -> Void) async {
        await body()
    }

    // F1: pending intent must be cancelled by a later playback start or availability reset.
    func testPendingIntentCancelledByAvailableTrackStartOrReset() {
        let tracks = makeTracks(5)
        let model = AlbumTrackAvailabilityModel(hasProvider: true)
        XCTAssertEqual(model.playDecision(for: tracks[0].id, tracks: tracks), .deferUntilAvailable)
        XCTAssertEqual(model.pendingPlayTrackID, tracks[0].id)

        _ = model.applyResolved(trackID: tracks[1].id, value: .available, tracks: tracks)
        let decisionB = model.playDecision(for: tracks[1].id, tracks: tracks)
        guard case .start = decisionB else { return XCTFail("available track B must start") }
        XCTAssertNil(model.pendingPlayTrackID, "starting available track B must cancel pending intent A")
        XCTAssertNil(model.applyResolved(trackID: tracks[0].id, value: .available, tracks: tracks),
                     "late availability resolution of A must not hijack playback after B started")

        // Reset availability must also drop pending intent.
        XCTAssertEqual(model.playDecision(for: tracks[2].id, tracks: tracks), .deferUntilAvailable)
        model.resetAvailability()
        XCTAssertNil(model.pendingPlayTrackID, "resetAvailability must clear pendingPlayTrackID")
        XCTAssertNil(model.applyResolved(trackID: tracks[2].id, value: .available, tracks: tracks),
                     "late resolution after reset must not start stale playback")
    }

    // Bulk queue composition: first/middle/all missing and pending tracks.
    func testBulkPlayableQueueOrderAndMissingPendingExclusion() {
        let tracks = makeTracks(6)
        let model = AlbumTrackAvailabilityModel(hasProvider: true)
        // First missing:
        _ = model.applyResolved(trackID: tracks[0].id, value: .missing, tracks: tracks)
        for i in 1..<6 { _ = model.applyResolved(trackID: tracks[i].id, value: .available, tracks: tracks) }
        XCTAssertEqual(model.playableTracks(from: tracks).map(\.id), (1..<6).map { tracks[$0].id },
                       "first missing track excluded; remaining available tracks keep original order")
        if case .start(let start) = model.playDecision(for: tracks[1].id, tracks: tracks) {
            XCTAssertEqual(start.queue[start.startIndex].id, tracks[1].id)
            XCTAssertEqual(start.queue.map(\.id), (1..<6).map { tracks[$0].id })
        } else {
            XCTFail("track 1 playable after first track missing")
        }

        // Middle missing (fresh model so only middle track is missing):
        let midModel = AlbumTrackAvailabilityModel(hasProvider: true)
        for i in 0..<6 where i != 3 { _ = midModel.applyResolved(trackID: tracks[i].id, value: .available, tracks: tracks) }
        _ = midModel.applyResolved(trackID: tracks[3].id, value: .missing, tracks: tracks)
        XCTAssertEqual(midModel.playableTracks(from: tracks).map(\.id), [0, 1, 2, 4, 5].map { tracks[$0].id },
                       "middle missing track excluded with relative available order preserved")

        // Pending track mixed in: bulk immediate queue must only contain known non-missing resolved tracks.
        let model2 = AlbumTrackAvailabilityModel(hasProvider: true)
        _ = model2.applyResolved(trackID: tracks[0].id, value: .available, tracks: tracks)
        _ = model2.applyResolved(trackID: tracks[2].id, value: .missing, tracks: tracks)
        _ = model2.applyResolved(trackID: tracks[3].id, value: .available, tracks: tracks)
        // tracks[1] and tracks[4,5] remain unresolved (pending).
        XCTAssertEqual(model2.playableTracks(from: tracks).map(\.id), [tracks[0].id, tracks[3].id],
                       "immediate bulk queue excludes both confirmed missing and unresolved pending tracks, preserving available order")

        // All missing:
        let allMissing = AlbumTrackAvailabilityModel(hasProvider: true)
        for t in tracks { _ = allMissing.applyResolved(trackID: t.id, value: .missing, tracks: tracks) }
        XCTAssertTrue(allMissing.playableTracks(from: tracks).isEmpty, "all-missing playable queue must be empty")
    }

    // Engine-level windowless proof: Add to Queue never interrupts, missing URLs never reach player.
    func testEngineQueueOperationsExcludeMissingAndAddToQueueDoesNotInterrupt() {
        let tracks = makeTracks(6)
        let model = AlbumTrackAvailabilityModel(hasProvider: true)
        _ = model.applyResolved(trackID: tracks[0].id, value: .available, tracks: tracks)
        _ = model.applyResolved(trackID: tracks[1].id, value: .missing, tracks: tracks)
        _ = model.applyResolved(trackID: tracks[2].id, value: .available, tracks: tracks)
        _ = model.applyResolved(trackID: tracks[3].id, value: .available, tracks: tracks)
        _ = model.applyResolved(trackID: tracks[4].id, value: .available, tracks: tracks)
        _ = model.applyResolved(trackID: tracks[5].id, value: .available, tracks: tracks)
        let (engine, player) = makeEngine()

        // Play starting at track 2 (or queue of playable tracks): current is track 2.
        let initialQueue = model.playableTracks(from: tracks)
        engine.setQueue(initialQueue, startingAt: 0)
        engine.play()
        XCTAssertEqual(engine.currentItem?.id, tracks[0].id)
        XCTAssertEqual(engine.state, .playing)

        // Add to Queue while playing: current track and playing state untouched, queued items ordered & missing-free.
        engine.playLater(model.playableTracks(from: tracks))
        XCTAssertEqual(engine.currentItem?.id, tracks[0].id, "Add to Queue never interrupts current track")
        XCTAssertEqual(engine.state, .playing, "Add to Queue never pauses current playback")
        let allQueued = engine.queue.map(\.id)
        XCTAssertFalse(allQueued.contains(tracks[1].id), "missing track URL never added to playback queue")
        let added = Array(allQueued.dropFirst(initialQueue.count))
        XCTAssertEqual(added, initialQueue.map(\.id), "appended tracks keep playable input order")
        XCTAssertFalse(player.replacedPaths.joined().contains(tracks[1].url.path), "player replaceItems never receives missing file URL")
    }

    private final class NonFirstGateBox: @unchecked Sendable {
        private let lock = NSLock()
        var started: [String] = []
        var active = 0
        var peak = 0
        private var conts: [String: CheckedContinuation<TrackAvailability, Never>] = [:]
        private func sync<T>(_ body: () -> T) -> T { lock.lock(); defer { lock.unlock() }; return body() }
        let firstID: String

        init(firstID: String) { self.firstID = firstID }

        func check(_ track: Music) async -> TrackAvailability {
            let value: TrackAvailability = await withCheckedContinuation { cont in
                self.sync {
                    started.append(track.id); active += 1; peak = max(peak, active)
                    conts[track.id] = cont
                }
            }
            self.sync { active -= 1 }
            return value
        }

        func resolveAllExceptFirst() -> Int {
            lock.lock()
            let keys = conts.keys.filter { $0 != firstID }
            let cs = keys.map { conts.removeValue(forKey: $0)! }
            lock.unlock()
            for c in cs { c.resume(returning: .available) }
            return keys.count
        }

        func resolveFirst() {
            lock.lock()
            let c = conts.removeValue(forKey: firstID)
            lock.unlock()
            c?.resume(returning: .available)
        }

        func state() -> (Int, Int, Int, [String]) {
            lock.lock(); defer { lock.unlock() }
            return (started.count, peak, active, started)
        }
    }

    func testLoaderSlowTrackDoesNotBlockQueueProgressAndStaysBounded() async {
        let tracks = makeTracks(24)
        let box = NonFirstGateBox(firstID: tracks[0].id)
        let loader = TrackAvailabilityLoader()
        var deliveredIDs: [String] = []
        loader.start(tracks: tracks, provider: { t in await box.check(t) }) { t, _ in deliveredIDs.append(t.id) }
        for _ in 0..<200 where box.state().0 < 8 { await Task.yield() }
        let (_, peak1, active1, started1) = box.state()
        XCTAssertEqual(peak1, 8, "at most 8 concurrent provider checks in flight; peak=\(peak1)")
        XCTAssertEqual(active1, 8)
        XCTAssertTrue(started1.contains(tracks[1].id) && started1.contains(tracks[7].id))
        // Release all except slow track 0: workers must continue and eventually start ALL other tracks even while track 0 still pending.
        for _ in 0..<20 where deliveredIDs.count < tracks.count - 1 {
            _ = box.resolveAllExceptFirst()
            for _ in 0..<2000 where deliveredIDs.count < tracks.count - 1 { await Task.yield() }
        }
        for _ in 0..<2000 where deliveredIDs.count < tracks.count - 1 { await Task.yield() }
        let (startedAfterOthers, peakAfter, activeAfter, startedList) = box.state()
        XCTAssertEqual(startedAfterOthers, tracks.count, "all non-slow tracks started even while track 0 still unresolved; started=\(startedAfterOthers)")
        XCTAssertTrue(startedList.contains(tracks[tracks.count - 1].id), "last track started without waiting for slow first track")
        XCTAssertLessThanOrEqual(peakAfter, 8, "peak concurrency stays <= cap during progress")
        XCTAssertEqual(activeAfter, 1, "only slow track 0 still in flight after all other tracks resolved")
        XCTAssertEqual(deliveredIDs.count, tracks.count - 1)
        XCTAssertFalse(deliveredIDs.contains(tracks[0].id), "slow first track never reported result while unresolved")
        box.resolveFirst()
        for _ in 0..<200 where box.state().2 > 0 { await Task.yield() }
    }

    // Pure row collection menu + helper hook (collectionMenuEntries exists on struct).
    func testCollectionMenuEnablementTruthTablePure() {
        let tracks = makeTracks(2)
        for (disabled, pendingDisabled, expected) in [
            (false, false, [true, true, true, true, true]),
            (false, true, [false, false, false, true, true]),
            (true, false, [false, false, false, true, true]),
        ] as [(Bool, Bool, [Bool])] {
            let row = ResonantTrackRow(
                variant: .album, track: tracks[0],
                disabled: disabled, playbackDisabled: pendingDisabled,
                allowsPendingPlayIntent: true,
                playlistActions: PlaylistActions(playlists: [], onAdd: { _, _ in }, onNew: { _ in }),
                onPlay: {},
                onOpenArtist: {})
            XCTAssertEqual(row.collectionMenuEntries.map(\.isEnabled), expected,
                           "menu items enablement pure struct check disabled=\(disabled) pending=\(pendingDisabled)")
        }
    }

    // F5 pure controller budget exhaustion must NOT invoke verified commit callback.
    private func findFirstOffscreenScrollView() -> (NSWindow, NSScrollView, NSView) {
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400),
                           styleMask: [.titled], backing: .buffered, defer: true)
        let cv = NSView(frame: NSRect(x: 0, y: 0, width: 600, height: 400))
        win.contentView = cv
        let sv = NSScrollView(frame: NSRect(x: 0, y: 0, width: 600, height: 300))
        let doc = NSView(frame: NSRect(x: 0, y: 0, width: 600, height: 2000))
        sv.documentView = doc
        cv.addSubview(sv)
        sv.layoutSubtreeIfNeeded()
        return (win, sv, cv)
    }

    func testControllerBudgetExhaustionDoesNotCommitPartialStateWindowless() {
        let (win, sv, cv) = findFirstOffscreenScrollView()
        // Window never ordered front -> zero on-screen window.
        var st = AlbumDetailState()
        st.scrollOffset = 300
        st.focusedTarget = .track("nonexistent-anchor-id") // anchor missing -> hits consumeBudget
        let controller = AlbumRestorationController(restored: st)
        var commitCalls = 0
        var lastCommittedFocus: DetailFocusTarget? = nil
        var steps = 0
        while controller.isRestoring, steps < 6000 {
            _ = controller.step(scrollView: sv, contentView: cv, window: win, onProgress: { _ in }) { _, f in
                commitCalls += 1
                lastCommittedFocus = f
            }
            steps += 1
        }
        XCTAssertFalse(controller.isRestoring, "controller terminated after bounded budget/deadline")
        XCTAssertTrue(controller.didHitAbortTimeout, "termination was via abort/timeout budget")
        XCTAssertEqual(commitCalls, 0, "budget/timeout abort must NOT invoke verified-commit callback overwriting router snapshot; got commitCalls=\(commitCalls) focus=\(String(describing: lastCommittedFocus))")
    }

    func testTitleDirectPlayRuleSharedTruthTableWindowless() {
        XCTAssertFalse(ResonantTrackRow.blocksDirectPlay(disabled: false, playbackDisabled: true, allowsPendingPlayIntent: true),
                       "pending track with pending intent allowed must route plain title pointer/Return/double to onPlay deferral")
        XCTAssertTrue(ResonantTrackRow.blocksDirectPlay(disabled: false, playbackDisabled: true, allowsPendingPlayIntent: false))
        XCTAssertTrue(ResonantTrackRow.blocksDirectPlay(disabled: true, playbackDisabled: false, allowsPendingPlayIntent: true),
                      "confirmed missing always blocks direct play even with intent flag")
        XCTAssertTrue(ResonantTrackRow.blocksDirectPlay(disabled: true, playbackDisabled: true, allowsPendingPlayIntent: true))
        XCTAssertFalse(ResonantTrackRow.blocksDirectPlay(disabled: false, playbackDisabled: false, allowsPendingPlayIntent: true))
    }

    func testPreferredArtistAnchorIndexPicksVisibleCompactOverOffscreenMainWindowless() {
        let mainOffscreen = CGRect(x: 100, y: -240, width: 140, height: 28)
        let compactVisible = CGRect(x: 900, y: 20, width: 120, height: 24)
        let clip = CGRect(x: 0, y: 0, width: 1100, height: 550)
        XCTAssertEqual(AlbumFocusTargetLookup.preferredAnchorIndex(frames: [mainOffscreen, compactVisible], visibleClipRect: clip), 1,
                       "deep scroll (compact bar visible, main artist offscreen) selects compact anchor for restore")
        XCTAssertEqual(AlbumFocusTargetLookup.preferredAnchorIndex(frames: [mainOffscreen, compactVisible], visibleClipRect: nil), 0)
        let mainVisible = CGRect(x: 200, y: 180, width: 140, height: 28)
        XCTAssertEqual(AlbumFocusTargetLookup.preferredAnchorIndex(frames: [mainVisible, compactVisible], visibleClipRect: clip), 0,
                       "when main hero anchor inside visible clip and first in order it is chosen")
    }

    func testLoaderCancelDropsResultsVsUncancelledControlWindowless() async {
        let tracks = Array(makeTracks(8).prefix(4))
        // Cancelled loader:
        let box1 = NonFirstGateBox(firstID: "none")
        let loader1 = TrackAvailabilityLoader()
        var delivered1: [String] = []
        loader1.start(tracks: tracks, provider: { t in await box1.check(t) }) { t, _ in delivered1.append(t.id) }
        for _ in 0..<200 where box1.state().0 < 4 { await Task.yield() }
        XCTAssertEqual(box1.state().0, 4, "4 initial worker checks started")
        loader1.cancel()
        _ = box1.resolveAllExceptFirst()
        for _ in 0..<300 { await Task.yield() }
        XCTAssertTrue(delivered1.isEmpty, "cancelled loader tasks must not deliver results after gates resolve; got \(delivered1)")

        // Uncancelled control loader: same gates resolved -> results delivered:
        let box2 = NonFirstGateBox(firstID: "none")
        let loader2 = TrackAvailabilityLoader()
        var delivered2: [String] = []
        loader2.start(tracks: tracks, provider: { t in await box2.check(t) }) { t, _ in delivered2.append(t.id) }
        for _ in 0..<200 where box2.state().0 < 4 { await Task.yield() }
        _ = box2.resolveAllExceptFirst()
        for _ in 0..<500 where delivered2.count < tracks.count { await Task.yield() }
        XCTAssertEqual(delivered2.count, tracks.count, "uncancelled control loader delivers all results")
    }
}
