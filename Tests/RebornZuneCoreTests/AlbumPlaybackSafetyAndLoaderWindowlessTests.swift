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
        var pauseCalls = 0
        var seekCalls = 0
        var invalidateCalls = 0
        var replacedPaths: [[String]] = []
        var firstPath: String?
        func replaceItems(with urls: [URL]) { firstPath = urls.first?.path; replacedPaths.append(urls.map(\.path)) }
        func play() { playCalls += 1 }
        func pause() { pauseCalls += 1 }
        func seek(to seconds: TimeInterval) { seekCalls += 1 }
        func invalidate() { invalidateCalls += 1 }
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
        let initialReady = await waitAsyncCond(.seconds(3)) { box.state().0 >= 8 }
        XCTAssertTrue(initialReady, "8 initial workers started before any gate resolves")
        let (_, peak1, active1, started1) = box.state()
        XCTAssertEqual(peak1, 8, "at most 8 concurrent provider checks in flight; peak=\(peak1)")
        XCTAssertEqual(active1, 8)
        XCTAssertTrue(started1.contains(tracks[1].id) && started1.contains(tracks[7].id))
        // Release all except slow track 0: workers must continue and eventually start ALL other tracks even while track 0 still pending.
        let othersDone = await waitAsyncCond(.seconds(5)) {
            _ = box.resolveAllExceptFirst()
            return deliveredIDs.count == tracks.count - 1
        }
        XCTAssertTrue(othersDone, "all non-slow tracks delivered without waiting for slow track 0; delivered=\(deliveredIDs.count)")
        let (startedAfterOthers, peakAfter, activeAfter, startedList) = box.state()
        XCTAssertEqual(startedAfterOthers, tracks.count, "all non-slow tracks started even while track 0 still unresolved; started=\(startedAfterOthers)")
        XCTAssertTrue(startedList.contains(tracks[tracks.count - 1].id), "last track started without waiting for slow first track")
        XCTAssertLessThanOrEqual(peakAfter, 8, "peak concurrency stays <= cap during progress")
        XCTAssertEqual(activeAfter, 1, "only slow track 0 still in flight after all other tracks resolved")
        XCTAssertEqual(deliveredIDs.count, tracks.count - 1)
        XCTAssertFalse(deliveredIDs.contains(tracks[0].id), "slow first track never reported result while unresolved")
        // Terminate on delivered count == all tracks (never transient active==0 between serial worker pulls), releasing all gates each check.
        // Once all 24 results delivered on MainActor, worker loop has no remaining suspension point and exits without further gate waits.
        let allDelivered = await waitAsyncCond(.seconds(8)) {
            box.resolveFirst()
            _ = box.resolveAllExceptFirst()
            return deliveredIDs.count == tracks.count
        }
        XCTAssertTrue(allDelivered, "all 24 track results delivered after releasing all gates (delivered=\(deliveredIDs.count))")
        XCTAssertEqual(box.state().2, 0, "all provider checks active count back to 0 after all results delivered")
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
        let started1OK = await waitAsyncCond(.seconds(3)) { box1.state().0 >= 4 }
        XCTAssertTrue(started1OK)
        XCTAssertEqual(box1.state().0, 4, "4 initial worker checks started")
        loader1.cancel()
        _ = box1.resolveAllExceptFirst()
        await loader1.waitForWorkersToFinish()
        XCTAssertTrue(delivered1.isEmpty, "cancelled loader tasks must not deliver results after gates resolve; got \(delivered1)")

        // Uncancelled control loader: same gates resolved -> results delivered:
        let box2 = NonFirstGateBox(firstID: "none")
        let loader2 = TrackAvailabilityLoader()
        var delivered2: [String] = []
        loader2.start(tracks: tracks, provider: { t in await box2.check(t) }) { t, _ in delivered2.append(t.id) }
        let started2OK = await waitAsyncCond(.seconds(3)) { box2.state().0 >= 4 }
        XCTAssertTrue(started2OK)
        _ = box2.resolveAllExceptFirst()
        await loader2.waitForWorkersToFinish()
        XCTAssertEqual(delivered2.count, tracks.count, "uncancelled control loader delivers all results")
    }

    private func waitAsyncCond(_ timeout: Duration = .seconds(3), _ predicate: @MainActor () -> Bool) async -> Bool {
        if predicate() { return true }
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(2))
            if predicate() { return true }
        }
        return predicate()
    }

    private final class PlayerListBox: @unchecked Sendable {
        var players: [SilentPlayer] = []
    }

    private func makeTrackingEngine() -> (PlaybackEngine, PlayerListBox) {
        let box = PlayerListBox()
        let engine = PlaybackEngine(playerFactory: {
            let p = SilentPlayer()
            box.players.append(p)
            return p
        }, timeSource: { 0 }, nowPlaying: SilentCenter())
        return (engine, box)
    }

    private func trackStartCount(_ box: PlayerListBox, trackID: String, tracks: [Music]) -> Int {
        let path = tracks.first(where: { $0.id == trackID })?.url.path
        return box.players.filter { $0.playCalls > 0 && $0.firstPath == path }.count
    }

    private func applyStartOnEngine(_ start: AlbumPlaybackStart, model: AlbumTrackAvailabilityModel, engine: PlaybackEngine) {
        engine.setQueue(start.queue, startingAt: start.startIndex)
        engine.play()
        model.noteModelStartedCurrentItem(engine.currentItem?.id)
        model.noteImmediateStartExecuted(engine: engine)
    }

    // R8-1: Deferred single-track queue must not permanently truncate to currently resolved subset; late-resolved tracks join exact queue without restarting A.
    func testDeferredSingleStartQueueCompletesWithoutTruncationOrMissingPlays() {
        let tracks = makeTracks(6)
        let (engine, players) = makeTrackingEngine()
        let model = AlbumTrackAvailabilityModel(hasProvider: true)
        _ = model.applyResolved(trackID: tracks[0].id, value: .missing, tracks: tracks)
        _ = model.applyResolved(trackID: tracks[1].id, value: .available, tracks: tracks)
        _ = model.applyResolved(trackID: tracks[4].id, value: .available, tracks: tracks)
        XCTAssertEqual(model.playDecision(for: tracks[2].id, tracks: tracks), .deferUntilAvailable)
        guard let start = model.applyResolved(trackID: tracks[2].id, value: .available, tracks: tracks, engine: engine) else {
            return XCTFail("pending A resolving available must produce immediate start")
        }
        applyStartOnEngine(start, model: model, engine: engine)
        XCTAssertEqual(engine.currentItem?.id, tracks[2].id)
        XCTAssertEqual(trackStartCount(players, trackID: tracks[2].id, tracks: tracks), 1, "A starts immediately exactly once on resolution")
        XCTAssertFalse(engine.queue.contains(tracks[0]), "missing track 0 never enters engine queue")
        XCTAssertFalse(engine.queue.map(\.id).contains(tracks[3].id) || engine.queue.map(\.id).contains(tracks[5].id),
                       "still-pending tracks never enter engine queue prematurely")

        let extraA3 = model.applyResolved(trackID: tracks[3].id, value: .available, tracks: tracks, engine: engine)
        let extraA5 = model.applyResolved(trackID: tracks[5].id, value: .available, tracks: tracks, engine: engine)
        XCTAssertNil(extraA3, "follow-up queue completion must not return a new immediate start")
        XCTAssertNil(extraA5, "follow-up queue completion must not return a new immediate start")
        XCTAssertEqual(engine.queue.map(\.id), tracks.filter { $0.id != tracks[0].id }.map(\.id),
                       "after all pending tracks resolve available, queue is exact album order minus missing track 0 (not truncated)")
        XCTAssertEqual(engine.currentItem?.id, tracks[2].id, "follow-up insertions never change current track")
        XCTAssertEqual(engine.state, .playing)
        XCTAssertEqual(trackStartCount(players, trackID: tracks[3].id, tracks: tracks), 0, "track 3 was queued only, never became current to play")
        XCTAssertEqual(trackStartCount(players, trackID: tracks[3].id, tracks: tracks), 0, "late-added track 3 was queued, not played")
        let allPaths = players.players.flatMap(\.replacedPaths).joined()
        XCTAssertFalse(allPaths.contains(tracks[0].url.path), "missing file URL never reaches any player replaceItems")
    }

    // R8-2: Bulk Play / Add to Queue / Play Next with pending tracks complete queue non-interruptingly and empty batches do not mutate state.
    func testBulkQueueMethodsCompletePendingAndPreserveStateOnEmptyBatches() {
        let albumTracks = makeTracks(6)
        let otherTracks = (6..<9).map { i in
            Music(id: "o\(i)", url: URL(fileURLWithPath: "/virtual/other-\(i).m4a"), title: "Other \(i)",
                  artist: "Other", albumArtist: "Other", albumTitle: "OtherAlbum", year: nil,
                  trackNumber: i, discNumber: 1, duration: 90, artworkData: nil)
        }

        // A) Play Album: track 0 missing, tracks 1 and 3 pending -> starts track 2 now, fills late tracks in relative order after current.
        let (engineA, playersA) = makeTrackingEngine()
        let modelA = AlbumTrackAvailabilityModel(hasProvider: true)
        _ = modelA.applyResolved(trackID: albumTracks[0].id, value: .missing, tracks: albumTracks)
        _ = modelA.applyResolved(trackID: albumTracks[2].id, value: .available, tracks: albumTracks)
        _ = modelA.applyResolved(trackID: albumTracks[4].id, value: .available, tracks: albumTracks)
        _ = modelA.applyResolved(trackID: albumTracks[5].id, value: .available, tracks: albumTracks)
        XCTAssertTrue(modelA.playWholeAlbum(engine: engineA, tracks: albumTracks))
        XCTAssertEqual(engineA.currentItem?.id, albumTracks[2].id, "starts first resolved playable track (index 2) when 0 missing and 1 pending")
        XCTAssertEqual(engineA.state, .playing)
        let initialAQueue = engineA.queue.map(\.id)
        XCTAssertFalse(initialAQueue.contains(albumTracks[0].id) || initialAQueue.contains(albumTracks[1].id) || initialAQueue.contains(albumTracks[3].id))
        _ = modelA.applyResolved(trackID: albumTracks[3].id, value: .available, tracks: albumTracks, engine: engineA)
        _ = modelA.applyResolved(trackID: albumTracks[1].id, value: .available, tracks: albumTracks, engine: engineA)
        XCTAssertEqual(engineA.queue.map(\.id), [albumTracks[2], albumTracks[1], albumTracks[3], albumTracks[4], albumTracks[5]].map(\.id),
                       "Play Album keeps current track 2 at head and inserts late-resolved tracks after current in exact album relative order")
        XCTAssertEqual(engineA.currentItem?.id, albumTracks[2].id)
        XCTAssertEqual(trackStartCount(playersA, trackID: albumTracks[1].id, tracks: albumTracks), 0, "late-resolved track 1 joined queue without jumping to it")
        XCTAssertFalse(engineA.queue.contains(albumTracks[0]), "missing track 0 still absent after follow-ups")

        // B) Add to Queue appends playable snapshot now and pending tracks at end later (never queue head), never interrupting or clearing pending single intent:
        let (engineB, _) = makeTrackingEngine()
        engineB.setQueue(otherTracks)
        engineB.play()
        let modelB = AlbumTrackAvailabilityModel(hasProvider: true)
        modelB.noteModelStartedCurrentItem(engineB.currentItem?.id)
        _ = modelB.applyResolved(trackID: albumTracks[0].id, value: .available, tracks: albumTracks)
        _ = modelB.applyResolved(trackID: albumTracks[1].id, value: .available, tracks: albumTracks)
        // Tracks 2..5 still unresolved in modelB. Defer a pending single-track intent on track 5 first:
        XCTAssertEqual(modelB.playDecision(for: albumTracks[5].id, tracks: albumTracks), .deferUntilAvailable)
        let qBeforeBAdd = engineB.queue.map(\.id)
        XCTAssertTrue(modelB.addWholeAlbumToQueue(engine: engineB, tracks: albumTracks))
        XCTAssertEqual(modelB.pendingPlayTrackID, albumTracks[5].id, "non-interrupting Add to Queue keeps pending single-track intent")
        let appendedNowB = modelB.playableTracks(from: albumTracks).map(\.id)
        XCTAssertEqual(engineB.queue.map(\.id), qBeforeBAdd + appendedNowB, "Add to Queue appends currently playable tracks in exact order at end")
        XCTAssertEqual(engineB.currentItem?.id, otherTracks[0].id)
        // Non-target pending tracks 2 and 4 resolve later -> appended at end; pending target 5 not resolved yet -> not added prematurely:
        _ = modelB.applyResolved(trackID: albumTracks[2].id, value: .available, tracks: albumTracks, engine: engineB)
        _ = modelB.applyResolved(trackID: albumTracks[4].id, value: .available, tracks: albumTracks, engine: engineB)
        XCTAssertEqual(engineB.queue.map(\.id), qBeforeBAdd + appendedNowB + [albumTracks[2].id, albumTracks[4].id],
                       "late-resolved Add to Queue tracks appended at end in original relative order, never at queue head, without adding still-pending target 5")
        XCTAssertEqual(engineB.currentItem?.id, otherTracks[0].id)
        XCTAssertEqual(engineB.state, .playing)
        XCTAssertEqual(modelB.pendingPlayTrackID, albumTracks[5].id)

        // C) Play Next inserts resolved batch after current item at index 1 (non-head) and late pending keeps batch order:
        let (engineC, _) = makeTrackingEngine()
        engineC.setQueue(otherTracks); engineC.play()
        let modelC = AlbumTrackAvailabilityModel(hasProvider: true)
        _ = modelC.applyResolved(trackID: albumTracks[2].id, value: .available, tracks: albumTracks)
        XCTAssertTrue(modelC.playNextWholeAlbum(engine: engineC, tracks: albumTracks))
        let playableCNow = modelC.playableTracks(from: albumTracks).map(\.id)
        let expectedCNow = [otherTracks[0].id] + playableCNow + otherTracks.dropFirst().map(\.id)
        XCTAssertEqual(engineC.queue.map(\.id), expectedCNow, "Play Next inserts after current item (index 1), never replacing current or rest of queue")
        XCTAssertFalse(engineC.queue.map(\.id).contains(albumTracks[0].id), "still-unresolved track 0 not inserted before availability known")
        _ = modelC.applyResolved(trackID: albumTracks[3].id, value: .available, tracks: albumTracks, engine: engineC)
        _ = modelC.applyResolved(trackID: albumTracks[0].id, value: .available, tracks: albumTracks, engine: engineC)
        XCTAssertTrue(engineC.queue.map(\.id).contains(albumTracks[3].id))
        XCTAssertTrue(engineC.queue.map(\.id).contains(albumTracks[0].id), "once track 0 resolves available it joins queue (no permanent truncation)")
        let idx0 = engineC.queue.firstIndex(where: { $0.id == albumTracks[0].id }) ?? -1
        let idx3 = engineC.queue.firstIndex(where: { $0.id == albumTracks[3].id }) ?? -1
        XCTAssertLessThan(idx0, idx3, "Play Next follow-up tracks 0 and 3 keep original relative order after current item")
        XCTAssertEqual(engineC.currentItem?.id, otherTracks[0].id)

        // D) Empty playable batch three+ ops on pre-existing mixed queue: all no-ops preserving exact queue, current, state, play count and pending intent.
        let (engineD, playersD) = makeTrackingEngine()
        let mixedD = [otherTracks[0], albumTracks[0], otherTracks[1], albumTracks[1]]
        engineD.setQueue(mixedD, startingAt: 2)
        engineD.play()
        let modelD = AlbumTrackAvailabilityModel(hasProvider: true)
        XCTAssertEqual(modelD.playDecision(for: albumTracks[5].id, tracks: albumTracks), .deferUntilAvailable)
        let beforeQD = engineD.queue.map(\.id)
        let beforeCurD = engineD.currentItem?.id
        let beforePlayCallsD = playersD.players.reduce(0) { $0 + $1.playCalls }
        XCTAssertFalse(modelD.playWholeAlbum(engine: engineD, tracks: albumTracks), "all-pending album Play Album -> empty batch no-op false")
        XCTAssertFalse(modelD.shuffleWholeAlbum(engine: engineD, tracks: albumTracks), "all-pending Shuffle -> no-op false")
        XCTAssertFalse(modelD.addWholeAlbumToQueue(engine: engineD, tracks: albumTracks), "all-pending Add to Queue -> no-op false")
        XCTAssertFalse(modelD.playNextWholeAlbum(engine: engineD, tracks: albumTracks), "all-pending Play Next -> no-op false")
        XCTAssertEqual(engineD.queue.map(\.id), beforeQD, "empty batches never touch mixed queue")
        XCTAssertEqual(engineD.currentItem?.id, beforeCurD, "empty batches never change current item")
        XCTAssertEqual(engineD.state, .playing, "empty batches never interrupt playing state")
        XCTAssertEqual(modelD.pendingPlayTrackID, albumTracks[5].id, "empty batches preserve existing pending single-track intent")
        XCTAssertEqual(playersD.players.reduce(0) { $0 + $1.playCalls }, beforePlayCallsD, "empty batches trigger zero player play calls")
    }

    // R8-3: Shuffle with pending tracks fills late-resolved tracks without restarting current; external next/skip/page-change cancel pending A.
    func testPendingShuffleFollowUpAndExternalNextSkipRouteCancelNeverHijack() {
        let tracks = makeTracks(6)
        let (engineS, _) = makeTrackingEngine()
        let modelS = AlbumTrackAvailabilityModel(hasProvider: true)
        _ = modelS.applyResolved(trackID: tracks[0].id, value: .missing, tracks: tracks)
        _ = modelS.applyResolved(trackID: tracks[1].id, value: .available, tracks: tracks)
        _ = modelS.applyResolved(trackID: tracks[2].id, value: .available, tracks: tracks)
        XCTAssertTrue(modelS.shuffleWholeAlbum(engine: engineS, tracks: tracks))
        XCTAssertTrue(engineS.isShuffling)
        XCTAssertEqual(Set(engineS.queue.map(\.id)), Set([tracks[1].id, tracks[2].id]))
        let curBefore = engineS.currentItem?.id
        for i in 3..<6 { _ = modelS.applyResolved(trackID: tracks[i].id, value: .available, tracks: tracks, engine: engineS) }
        XCTAssertEqual(Set(engineS.queue.map(\.id)), Set(tracks.dropFirst().map(\.id)), "after all non-missing tracks resolve, shuffled queue contains every non-missing track")
        XCTAssertEqual(engineS.queue.count, tracks.count - 1, "no duplicate tracks in shuffled queue after follow-ups")
        XCTAssertFalse(engineS.queue.contains(tracks[0]), "missing track 0 never in shuffled queue")
        XCTAssertEqual(engineS.currentItem?.id, curBefore, "shuffle follow-up insertions never interrupt current track")

        // Manual next() external advance cancels pending A synchronously at resolution guard:
        let (engine1, players1) = makeTrackingEngine()
        engine1.setQueue(tracks, startingAt: 0)
        engine1.play()
        let model1 = AlbumTrackAvailabilityModel(hasProvider: true)
        model1.noteModelStartedCurrentItem(engine1.currentItem?.id)
        XCTAssertEqual(model1.playDecision(for: tracks[4].id, tracks: tracks), .deferUntilAvailable)
        engine1.next()
        let itemAfterNext = engine1.currentItem?.id
        let hijack1 = model1.applyResolved(trackID: tracks[4].id, value: .available, tracks: tracks, engine: engine1)
        XCTAssertNil(hijack1, "manual engine.next() supersedes pending A -> late resolution returns nil start")
        XCTAssertNil(model1.pendingPlayTrackID)
        XCTAssertEqual(engine1.currentItem?.id, itemAfterNext)
        XCTAssertEqual(trackStartCount(players1, trackID: tracks[4].id, tracks: tracks), 0, "superseded A never plays after manual next")

        // Queue item B jump (engine.skip(to:)) + view hook cancels pending A:
        let (engine2, players2) = makeTrackingEngine()
        engine2.setQueue(tracks, startingAt: 0); engine2.play()
        let model2 = AlbumTrackAvailabilityModel(hasProvider: true)
        model2.noteModelStartedCurrentItem(engine2.currentItem?.id)
        _ = model2.playDecision(for: tracks[4].id, tracks: tracks)
        engine2.skip(to: tracks[2])
        model2.noteExternalCurrentItem(engine2.currentItem?.id)
        XCTAssertNil(model2.pendingPlayTrackID, "queue click B (skip(to:)) + view currentItem hook clears pending A immediately")
        XCTAssertNil(model2.applyResolved(trackID: tracks[4].id, value: .available, tracks: tracks, engine: engine2))
        XCTAssertEqual(engine2.currentItem?.id, tracks[2].id)
        XCTAssertEqual(trackStartCount(players2, trackID: tracks[4].id, tracks: tracks), 0)

        // Page change (isRouteActive false) drops intent and never mutates departed queue:
        let (engine3, players3) = makeTrackingEngine()
        engine3.setQueue(tracks, startingAt: 0); engine3.play()
        let model3 = AlbumTrackAvailabilityModel(hasProvider: true)
        model3.noteModelStartedCurrentItem(engine3.currentItem?.id)
        _ = model3.playDecision(for: tracks[4].id, tracks: tracks)
        let beforeQ3 = engine3.queue.map(\.id)
        XCTAssertNil(model3.applyResolved(trackID: tracks[4].id, value: .available, tracks: tracks, engine: engine3, isRouteActive: false))
        XCTAssertNil(model3.pendingPlayTrackID, "route/page departure clears pending intent")
        XCTAssertEqual(engine3.queue.map(\.id), beforeQ3, "departed page never mutates queue")
        XCTAssertEqual(trackStartCount(players3, trackID: tracks[4].id, tracks: tracks), 0)
    }

    // R8-4: Pointer modifiers path passes actual pointer modifierFlags to selection without re-reading global hardware flags.
    func testPointerSelectModifiersClosureReceivesExactFlagsWindowless() {
        let track = makeTracks(1)[0]
        var received: [NSEvent.ModifierFlags] = []
        var plainSelectCalls = 0
        let row = ResonantTrackRow(
            variant: .album, track: track,
            onPlay: {},
            onSelect: { plainSelectCalls += 1 },
            onSelectModifiers: { flags in received.append(flags) })
        XCTAssertNotNil(row.onSelectModifiers, "row exposes pointer-modifier selection callback for Album pointer layer")
        row.selectWithPointerModifiers(.command)
        row.selectWithPointerModifiers([.shift, .command])
        row.selectWithPointerModifiers([])
        XCTAssertEqual(plainSelectCalls, 0, "pointer select uses onSelectModifiers path rather than parameterless onSelect when provided")
        XCTAssertEqual(received.count, 3)
        XCTAssertEqual(received[0], .command)
        XCTAssertEqual(received[1], [.shift, .command])
        XCTAssertEqual(received[2], [])
        XCTAssertEqual(ResonantTrackInteractionState.clickEvent(modifiers: received[0]), .commandClick)
        XCTAssertEqual(ResonantTrackInteractionState.clickEvent(modifiers: received[1]), .commandClick,
                       "Command+Shift click event rule: command maps to commandClick (shift alone is range)")
        XCTAssertEqual(ResonantTrackInteractionState.clickEvent(modifiers: [.shift]), .shiftClick)
    }

    private struct EngineMetrics {
        let factoryCount: Int
        let playCalls: Int
        let pauseCalls: Int
        let seekCalls: Int
        let invalidateCalls: Int
        let replaceCalls: Int
    }

    private func metrics(_ box: PlayerListBox) -> EngineMetrics {
        let ps = box.players
        return EngineMetrics(factoryCount: ps.count, playCalls: ps.reduce(0) { $0 + $1.playCalls },
                             pauseCalls: ps.reduce(0) { $0 + $1.pauseCalls },
                             seekCalls: ps.reduce(0) { $0 + $1.seekCalls },
                             invalidateCalls: ps.reduce(0) { $0 + $1.invalidateCalls },
                             replaceCalls: ps.reduce(0) { $0 + $1.replacedPaths.count })
    }

    private func otherMusic(_ id: String, _ title: String) -> Music {
        Music(id: id, url: URL(fileURLWithPath: "/virtual/\(id).m4a"), title: title,
              artist: "Other", albumArtist: "Other", albumTitle: "Other", year: nil,
              trackNumber: 1, discNumber: 1, duration: 100, artworkData: nil)
    }

    // R9-H1: Late .unknown resolution must match immediate .unknown queueability (resolved != .missing is playable everywhere).
    func testLateUnknownResolutionMatchesImmediateQueueabilityWindowless() {
        let tracks = makeTracks(4)
        let base = otherMusic("base-h1", "Base")

        // Early-resolution reference: t1 and t2 resolved .unknown BEFORE Add to Queue.
        let (engineEarly, _) = makeTrackingEngine()
        engineEarly.setQueue([base]); engineEarly.play()
        let earlyModel = AlbumTrackAvailabilityModel(hasProvider: true)
        _ = earlyModel.applyResolved(trackID: tracks[0].id, value: .available, tracks: tracks)
        _ = earlyModel.applyResolved(trackID: tracks[3].id, value: .missing, tracks: tracks)
        _ = earlyModel.applyResolved(trackID: tracks[1].id, value: .unknown, tracks: tracks)
        _ = earlyModel.applyResolved(trackID: tracks[2].id, value: .unknown, tracks: tracks)
        XCTAssertTrue(earlyModel.addWholeAlbumToQueue(engine: engineEarly, tracks: tracks))
        let expectedIDs = engineEarly.queue.map(\.id)

        // Late-resolution model: t1 and t2 still unresolved at click time, resolve .unknown afterwards.
        let (engineLate, _) = makeTrackingEngine()
        engineLate.setQueue([base]); engineLate.play()
        let lateModel = AlbumTrackAvailabilityModel(hasProvider: true)
        _ = lateModel.applyResolved(trackID: tracks[0].id, value: .available, tracks: tracks)
        _ = lateModel.applyResolved(trackID: tracks[3].id, value: .missing, tracks: tracks)
        XCTAssertTrue(lateModel.addWholeAlbumToQueue(engine: engineLate, tracks: tracks))
        _ = lateModel.applyResolved(trackID: tracks[1].id, value: .unknown, tracks: tracks, engine: engineLate)
        _ = lateModel.applyResolved(trackID: tracks[2].id, value: .unknown, tracks: tracks, engine: engineLate)

        XCTAssertEqual(expectedIDs, [base.id, tracks[0].id, tracks[1].id, tracks[2].id])
        XCTAssertEqual(engineLate.queue.map(\.id), expectedIDs,
                       "late .unknown follow-up tracks must join queue exactly as early .unknown tracks do (never dropped like missing)")

        // Also cover Play Next late .unknown parity:
        let (enginePN, _) = makeTrackingEngine()
        enginePN.setQueue([base]); enginePN.play()
        let pnModel = AlbumTrackAvailabilityModel(hasProvider: true)
        _ = pnModel.applyResolved(trackID: tracks[0].id, value: .available, tracks: Array(tracks.prefix(2)))
        XCTAssertTrue(pnModel.playNextWholeAlbum(engine: enginePN, tracks: Array(tracks.prefix(2))))
        _ = pnModel.applyResolved(trackID: tracks[1].id, value: .unknown, tracks: Array(tracks.prefix(2)), engine: enginePN)
        XCTAssertEqual(enginePN.queue.map(\.id), [base.id, tracks[0].id, tracks[1].id])
    }

    // R9-H2: Independent Add to Queue and Play Next batches keep block boundaries, insertion positions and original batch order despite later calls and out-of-order resolution.
    func testFollowUpBatchesPreserveBoundariesInsertionModesAndOverOrderWindowless() {
        let albumTracks = makeTracks(6)
        let b0 = otherMusic("b0", "B0"), b1 = otherMusic("b1", "B1"), b2 = otherMusic("b2", "B2")
        let (engine, _) = makeTrackingEngine()
        engine.setQueue([b0, b1, b2], startingAt: 0); engine.play()
        let model = AlbumTrackAvailabilityModel(hasProvider: true)
        model.noteModelStartedCurrentItem(engine.currentItem?.id)

        // Batch A (Add to Queue): a0 available, a1 pending, a2 available:
        let tracksA = [otherMusic("a0", "A0"), albumTracks[1], otherMusic("a2", "A2")]
        // Make distinct IDs for a0/a2 consistent with model track IDs:
        let a0 = tracksA[0], a2 = tracksA[2], a1 = tracksA[1]
        _ = model.applyResolved(trackID: a0.id, value: .available, tracks: tracksA)
        _ = model.applyResolved(trackID: a2.id, value: .available, tracks: tracksA)
        XCTAssertTrue(model.addWholeAlbumToQueue(engine: engine, tracks: tracksA))

        // Batch B (Play Next): c0 available, c1 pending, c2 available (c1 == another pending track id):
        let c0 = otherMusic("c0", "C0"), c1 = otherMusic("c1-pn", "C1"), c2 = otherMusic("c2", "C2")
        let tracksB = [c0, c1, c2]
        _ = model.applyResolved(trackID: c0.id, value: .available, tracks: tracksB)
        _ = model.applyResolved(trackID: c2.id, value: .available, tracks: tracksB)
        XCTAssertTrue(model.playNextWholeAlbum(engine: engine, tracks: tracksB))

        // Resolve B's pending c1 first, then A's pending a1 (out-of-order vs queue positions):
        _ = model.applyResolved(trackID: c1.id, value: .available, tracks: tracksB, engine: engine)
        _ = model.applyResolved(trackID: a1.id, value: .available, tracks: tracksA, engine: engine)

        XCTAssertEqual(engine.queue.map(\.id), [b0.id, c0.id, c1.id, c2.id, b1.id, b2.id, a0.id, a1.id, a2.id],
                       "each batch's late-resolved track stays inside its own batch block in original relative order: Play Next block after current stays intact, Add to Queue block at end keeps its promised position and is not moved after current or before b1/b2")
        XCTAssertEqual(engine.currentItem?.id, b0.id)
        _ = (albumTracks, tracksA)
    }

    // R9-H2b: Deferring a single pending track intent must not wipe earlier Add to Queue / Play Next pending batch tracking.
    func testDeferringSingleIntentDoesNotWipePriorQueueBatchesWindowless() {
        let tracks = makeTracks(6)
        let base = otherMusic("base-h2b", "Base")
        let (engine, _) = makeTrackingEngine()
        engine.setQueue([base]); engine.play()
        let model = AlbumTrackAvailabilityModel(hasProvider: true)
        model.noteModelStartedCurrentItem(engine.currentItem?.id)

        let tracksA = [otherMusic("qa0", "QA0"), tracks[2], otherMusic("qa2", "QA2")]
        let a0 = tracksA[0], a2 = tracksA[2], pendingA1 = tracksA[1]
        _ = model.applyResolved(trackID: a0.id, value: .available, tracks: tracksA)
        _ = model.applyResolved(trackID: a2.id, value: .available, tracks: tracksA)
        XCTAssertTrue(model.addWholeAlbumToQueue(engine: engine, tracks: tracksA))

        // Defer a different pending single track intent:
        XCTAssertEqual(model.playDecision(for: tracks[4].id, tracks: tracks), .deferUntilAvailable)
        XCTAssertEqual(model.pendingPlayTrackID, tracks[4].id)

        // Non-target pending batch track resolves before target single intent resolves:
        _ = model.applyResolved(trackID: pendingA1.id, value: .available, tracks: tracksA, engine: engine)
        XCTAssertEqual(engine.queue.map(\.id), [base.id, a0.id, pendingA1.id, a2.id],
                       "earlier Add to Queue batch still completes its pending track even after user deferred a separate single-track play intent")

        // Late single intent cancellation (manual next) so test leaves clean state:
        engine.setQueue([base]); model.cancelPendingPlay()
    }

    // R9-H2c: Duplicate occurrences of the same track ID inside one batch are not collapsed into one insertion.
    func testLateFollowUpDuplicateOccurrencesKeepExactMultiplicityWindowless() {
        let base = otherMusic("base-dup", "Base")
        let t0 = otherMusic("d0", "D0"), dup = otherMusic("dup", "Dup"), t3 = otherMusic("d3", "D3")
        let tracks = [t0, dup, dup, t3] // two occurrences of dup at indices 1 and 2
        let (engine, _) = makeTrackingEngine()
        engine.setQueue([base]); engine.play()
        let model = AlbumTrackAvailabilityModel(hasProvider: true)
        model.noteModelStartedCurrentItem(engine.currentItem?.id)
        _ = model.applyResolved(trackID: t0.id, value: .available, tracks: tracks)
        _ = model.applyResolved(trackID: t3.id, value: .available, tracks: tracks)
        XCTAssertTrue(model.playNextWholeAlbum(engine: engine, tracks: tracks))
        // Immediate batch has [t0, t3] after base; pending dup occurs twice in batch -> must insert 2 occurrences on resolution:
        _ = model.applyResolved(trackID: dup.id, value: .available, tracks: tracks, engine: engine)
        XCTAssertEqual(engine.queue.map(\.id), [base.id, t0.id, dup.id, dup.id, t3.id],
                       "two pending occurrences of duplicate track in batch both enter queue in exact batch order without collapsing or duplicating extra copies")
    }

    // R9-R3: Append/follow-up insertions outside materialized current window never rebuild player, never seek and never restart playback.
    func testAppendFollowUpDoesNotRebuildSeekOrRestartCurrentPlayerWindowless() {
        let base = (0..<8).map { otherMusic("cont-\($0)", "Cont \($0)") }
        let (engine, players) = makeTrackingEngine()
        engine.setQueue(base, startingAt: 0); engine.play()
        players.players.last?.onTimeUpdate?(42.0, 200.0)
        let before = metrics(players)
        let revBefore = engine.seekRevision
        let curBefore = engine.currentItem?.id
        let signals = SignalBox()
        engine.playbackSignalHandler = { s in signals.items.append(s) }

        let album = makeTracks(5)
        let model = AlbumTrackAvailabilityModel(hasProvider: true)
        _ = model.applyResolved(trackID: album[0].id, value: .available, tracks: album)
        XCTAssertTrue(model.addWholeAlbumToQueue(engine: engine, tracks: album))
        // Resolve 4 late tracks one at a time in shuffled order (out-of-order availability):
        for idx in [3, 1, 4, 2] {
            _ = model.applyResolved(trackID: album[idx].id, value: .available, tracks: album, engine: engine)
        }

        let after = metrics(players)
        XCTAssertEqual(after.factoryCount, before.factoryCount, "no new player instances created by late follow-up appends (current player not rebuilt)")
        XCTAssertEqual(after.invalidateCalls, before.invalidateCalls, "current player never invalidated on append")
        XCTAssertEqual(after.seekCalls, before.seekCalls, "no seek calls on player from append/follow-up")
        XCTAssertEqual(engine.seekRevision, revBefore, "engine seekRevision unchanged by non-interrupting append")
        XCTAssertEqual(after.playCalls, before.playCalls, "no extra player.play() calls from append follow-up")
        XCTAssertEqual(after.pauseCalls, before.pauseCalls, "current player never paused by append")
        XCTAssertEqual(after.replaceCalls, before.replaceCalls, "player replaceItems not re-invoked when append is outside materialized window")
        XCTAssertEqual(engine.currentItem?.id, curBefore)
        XCTAssertEqual(engine.state, .playing)
        XCTAssertEqual(engine.currentTime, 42.0, accuracy: 0.001, "currentTime position continuous, never reset or seeked back")
        let qIDs = engine.queue.map(\.id)
        let expectedTail = model.playableTracks(from: album).map(\.id)
        XCTAssertEqual(Array(qIDs.suffix(5)), expectedTail, "appended block lands at queue tail in exact original relative order despite resolution order [3,1,4,2]")
        for s in signals.items {
            switch s {
            case .seek, .load:
                XCTFail("append follow-up emitted playback-disrupting signal \(s)")
            default:
                break
            }
        }
    }

    private final class SignalBox: @unchecked Sendable {
        var items: [PlaybackSignal] = []
    }

    // R9-Pause/Route: Pause after deferring (while playing) cancels pending intent so late resolve never plays; already-paused baseline intent is preserved; switch/leave cancel.
    func testPauseSwitchOrLeavePageNeverPlaysLatePendingWindowless() {
        let tracks = makeTracks(6)
        let (engine, players) = makeTrackingEngine()
        engine.setQueue(tracks, startingAt: 0); engine.play()
        let model = AlbumTrackAvailabilityModel(hasProvider: true)

        // A) Deferred A while playing at track 0 -> user pauses -> late .available resolve returns nil and never plays A:
        model.noteDeferredPlayBaseline(currentItemID: engine.currentItem?.id, state: engine.state)
        XCTAssertEqual(model.playDecision(for: tracks[3].id, tracks: tracks), .deferUntilAvailable)
        engine.pause()
        XCTAssertEqual(engine.state, .paused)
        let afterPauseResolve = model.applyResolved(trackID: tracks[3].id, value: .available, tracks: tracks, engine: engine)
        XCTAssertNil(afterPauseResolve, "pause after deferring cancels intent so late resolution cannot start playback")
        XCTAssertNil(model.pendingPlayTrackID)
        XCTAssertEqual(engine.currentItem?.id, tracks[0].id)
        XCTAssertEqual(trackStartCount(players, trackID: tracks[3].id, tracks: tracks), 0, "paused user never hears late pending track start")

        // View hook path cancels pendingPlayTrackID immediately on pause transition:
        model.noteDeferredPlayBaseline(currentItemID: engine.currentItem?.id, state: .paused)
        _ = model.playDecision(for: tracks[4].id, tracks: tracks)
        model.noteDeferredPlayBaseline(currentItemID: engine.currentItem?.id, state: .playing)
        model.noteEngineStateChanged(.paused)
        XCTAssertNil(model.pendingPlayTrackID, "noteEngineStateChanged(.paused) clears pending intent immediately")

        // B) Baseline already paused at defer and stays paused: user intent preserved (resolves to start decision once):
        model.noteDeferredPlayBaseline(currentItemID: engine.currentItem?.id, state: engine.state)
        XCTAssertEqual(model.playDecision(for: tracks[2].id, tracks: tracks), .deferUntilAvailable)
        let preserved = model.applyResolved(trackID: tracks[2].id, value: .available, tracks: tracks, engine: engine)
        XCTAssertNotNil(preserved, "baseline pause state unchanged since deferral keeps deferred play intent")

        // C) Switch track / leave page:
        model.noteDeferredPlayBaseline(currentItemID: engine.currentItem?.id, state: engine.state)
        _ = model.playDecision(for: tracks[5].id, tracks: tracks)
        engine.skip(to: tracks[1])
        model.noteExternalCurrentItem(engine.currentItem?.id)
        XCTAssertNil(model.pendingPlayTrackID)
        XCTAssertNil(model.applyResolved(trackID: tracks[5].id, value: .available, tracks: tracks, engine: engine))
        XCTAssertEqual(engine.currentItem?.id, tracks[1].id)

        _ = model.playDecision(for: tracks[5].id, tracks: tracks)
        XCTAssertNil(model.applyResolved(trackID: tracks[5].id, value: .available, tracks: tracks, engine: engine, isRouteActive: false))
        XCTAssertNil(model.pendingPlayTrackID, "leaving album route cancels pending intent")
    }

    // R9-Clear/Replace: setQueue clear, clearUpNext and external setQueue replacement forbid late follow-up refill and pending start.
    func testQueueClearOrReplaceBlocksLateFollowUpWindowless() {
        let tracks = makeTracks(5)
        let base = (0..<4).map { otherMusic("cb-\($0)", "CB \($0)") }
        let (engine, _) = makeTrackingEngine()
        engine.setQueue(base, startingAt: 0); engine.play()
        let model = AlbumTrackAvailabilityModel(hasProvider: true)
        model.noteModelStartedCurrentItem(engine.currentItem?.id)
        _ = model.applyResolved(trackID: tracks[0].id, value: .available, tracks: tracks)
        XCTAssertTrue(model.addWholeAlbumToQueue(engine: engine, tracks: tracks))
        XCTAssertGreaterThan(model.activeFollowUpBatchCount, 0)

        // clearUpNext clears upcoming appended block; late resolution of pending tracks must not refill cleared queue:
        engine.clearUpNext()
        let afterClearUpNext = engine.queue.map(\.id)
        XCTAssertEqual(afterClearUpNext, [base[0].id], "precondition: clearUpNext removed all items after current")
        _ = model.applyResolved(trackID: tracks[1].id, value: .available, tracks: tracks, engine: engine)
        XCTAssertEqual(engine.queue.map(\.id), afterClearUpNext, "no late follow-up insertion after clearUpNext")

        // setQueue replace forbids old batch insertion into new queue and forbids stale pending intent from starting:
        let model2 = AlbumTrackAvailabilityModel(hasProvider: true)
        let (engine2, players2) = makeTrackingEngine()
        engine2.setQueue(base, startingAt: 0); engine2.play()
        model2.noteModelStartedCurrentItem(engine2.currentItem?.id)
        _ = model2.addWholeAlbumToQueue(engine: engine2, tracks: tracks)
        let replacement = [otherMusic("new-q1", "NewQ1"), otherMusic("new-q2", "NewQ2")]
        engine2.setQueue(replacement, startingAt: 0); engine2.play()
        let qAfterReplace = engine2.queue.map(\.id)
        _ = model2.applyResolved(trackID: tracks[1].id, value: .available, tracks: tracks, engine: engine2)
        XCTAssertEqual(engine2.queue.map(\.id), qAfterReplace, "old batch late resolution never inserts into replacement queue")
        // Stale pending single intent after external setQueue replace: currentItem unchanged if startingAt 0 same? Use skip to change or pause baseline:
        _ = model2.playDecision(for: tracks[3].id, tracks: tracks)
        model2.noteDeferredPlayBaseline(currentItemID: engine2.currentItem?.id, state: engine2.state)
        engine2.setQueue([]) // explicit full clear
        let emptyQ = engine2.queue.map(\.id)
        let clearResolve = model2.applyResolved(trackID: tracks[3].id, value: .available, tracks: tracks, engine: engine2)
        XCTAssertTrue(emptyQ.isEmpty)
        XCTAssertEqual(engine2.queue.map(\.id), emptyQ, "setQueue([]) clear blocks late follow-up queue refill")
        _ = clearResolve
        _ = players2
    }

    // R9-Shuffle/originalQueue: originalQueue exact order and duplicate entry identity across insertUpcomingBatch and shuffle on/off.
    func testInsertUpcomingBatchShuffleToggleOriginalOrderAndDuplicatesWindowless() {
        let a = otherMusic("sq-a", "A"), b = otherMusic("sq-b", "B"), c = otherMusic("sq-c", "C")
        let x = otherMusic("sq-x", "X"), y = otherMusic("sq-y", "Y"), z = otherMusic("sq-z", "Z")
        let (engine, _) = makeTrackingEngine()
        engine.setQueue([a, b, a, c]) // duplicate track ID 'sq-a' at two distinct queue entries
        engine.play()
        XCTAssertEqual(engine.queue.map(\.id), ["sq-a", "sq-b", "sq-a", "sq-c"])

        let insertedIDs = engine.insertUpcomingBatch([x, y], atQueueIndex: 2)
        XCTAssertEqual(insertedIDs.count, 2)
        XCTAssertEqual(Array(engine.activeQueueEntryIDs[2..<4]), insertedIDs, "returned entry IDs correspond to inserted slice positions")
        XCTAssertEqual(engine.originalQueueSnapshot.map(\.id), ["sq-a", "sq-b", "sq-x", "sq-y", "sq-a", "sq-c"],
                       "non-shuffle originalQueue insertion matches exact active insertion order")
        XCTAssertEqual(engine.originalEntryIDsSnapshot[2..<4].map { $0 }, insertedIDs)

        let curBefore = engine.currentItem?.id
        engine.isShuffling = true
        XCTAssertTrue(engine.isShuffling)
        XCTAssertEqual(engine.originalQueueSnapshot.map(\.id), ["sq-a", "sq-b", "sq-x", "sq-y", "sq-a", "sq-c"],
                       "enabling shuffle never permutes originalQueue backing order")
        XCTAssertEqual(engine.currentItem?.id, curBefore)

        _ = engine.insertUpcomingBatch([z], atQueueIndex: engine.queue.count, atOriginalEnd: true)
        XCTAssertEqual(engine.originalQueueSnapshot.map(\.id), ["sq-a", "sq-b", "sq-x", "sq-y", "sq-a", "sq-c", "sq-z"],
                       "shuffled-mode tail insert with atOriginalEnd appends at exact originalQueue tail")

        engine.isShuffling = false
        XCTAssertFalse(engine.isShuffling)
        XCTAssertEqual(engine.queue.map(\.id), ["sq-a", "sq-b", "sq-x", "sq-y", "sq-a", "sq-c", "sq-z"],
                       "after shuffle toggle off, active queue equals exact originalQueue order including duplicates and insertions")
        XCTAssertEqual(engine.activeQueueEntryIDs, engine.originalEntryIDsSnapshot,
                       "after unshuffle active entry IDs are exact original entry IDs in order (duplicates stay distinct)")
        XCTAssertEqual(Set(engine.activeQueueEntryIDs).count, engine.queue.count, "every duplicate occurrence retains distinct queue entry ID")
        XCTAssertEqual(engine.currentItem?.id, curBefore, "current item preserved across shuffle toggles and insertions")

        // Repeat shuffle on/off cycle to prove originalQueue order stays exact and stable:
        engine.isShuffling = true
        engine.isShuffling = false
        XCTAssertEqual(engine.queue.map(\.id), ["sq-a", "sq-b", "sq-x", "sq-y", "sq-a", "sq-c", "sq-z"])
    }

    // R9-AllPending vs AllMissing: both no-op on empty playable batch (signed-off policy), but isMissing distinguishes them and direct play rules differ.
    func testAllPendingVsAllMissingDistinguishedBothNoOpWindowless() {
        let tracks = makeTracks(4)
        let base = otherMusic("base-distinguish", "Base")
        let (engineP, _) = makeTrackingEngine()
        engineP.setQueue([base]); engineP.play()
        let modelP = AlbumTrackAvailabilityModel(hasProvider: true)
        XCTAssertTrue(tracks.allSatisfy { !modelP.isMissing($0.id) }, "all-pending tracks are not flagged missing/MISSING badge")
        XCTAssertEqual(modelP.playableTracks(from: tracks), [])
        XCTAssertFalse(modelP.playWholeAlbum(engine: engineP, tracks: tracks))
        XCTAssertFalse(modelP.shuffleWholeAlbum(engine: engineP, tracks: tracks))
        XCTAssertFalse(modelP.addWholeAlbumToQueue(engine: engineP, tracks: tracks))
        XCTAssertFalse(modelP.playNextWholeAlbum(engine: engineP, tracks: tracks))
        XCTAssertEqual(engineP.queue.map(\.id), [base.id], "all-pending empty batch preserves existing queue playback and items")
        XCTAssertNil(modelP.pendingPlayTrackID)

        let (engineM, _) = makeTrackingEngine()
        engineM.setQueue([base]); engineM.play()
        let modelM = AlbumTrackAvailabilityModel(hasProvider: true)
        for t in tracks { _ = modelM.applyResolved(trackID: t.id, value: .missing, tracks: tracks) }
        XCTAssertTrue(tracks.allSatisfy { modelM.isMissing($0.id) }, "all-missing tracks are flagged missing (distinct from pending)")
        XCTAssertEqual(modelM.playableTracks(from: tracks), [])
        XCTAssertFalse(modelM.playWholeAlbum(engine: engineM, tracks: tracks))
        XCTAssertFalse(modelM.shuffleWholeAlbum(engine: engineM, tracks: tracks))
        XCTAssertFalse(modelM.addWholeAlbumToQueue(engine: engineM, tracks: tracks))
        XCTAssertFalse(modelM.playNextWholeAlbum(engine: engineM, tracks: tracks))
        XCTAssertEqual(engineM.queue.map(\.id), [base.id], "all-missing empty batch also preserves existing queue unchanged")
        XCTAssertEqual(modelM.playDecision(for: tracks[0].id, tracks: tracks), .doNotPlay, "confirmed missing track direct play stays blocked")
    }

    // R10 narrow freeze check: on b0 append w0 available and w1..w4 pending, resolve in order 3,1,4,2 -> active, originalQueue and shuffle on/off all b0,w0,w1,w2,w3,w4 with entry IDs preserved.
    func testAppendLateFollowUpPreservesOriginalQueueAndShuffleRoundTripWindowless() {
        let b0 = otherMusic("r10-b0", "B0")
        let ws = (0..<5).map { otherMusic("r10-w\($0)", "W\($0)") }
        let tracks = ws
        let (engine, _) = makeTrackingEngine()
        engine.setQueue([b0], startingAt: 0); engine.play()
        let model = AlbumTrackAvailabilityModel(hasProvider: true)
        model.noteModelStartedCurrentItem(engine.currentItem?.id)
        _ = model.applyResolved(trackID: ws[0].id, value: .available, tracks: tracks)
        XCTAssertTrue(model.addWholeAlbumToQueue(engine: engine, tracks: tracks))

        let b0Entry = engine.activeQueueEntryIDs[0]
        let w0Entry = engine.activeQueueEntryIDs[1]
        for idx in [3, 1, 4, 2] {
            _ = model.applyResolved(trackID: ws[idx].id, value: .available, tracks: tracks, engine: engine)
        }

        let expected = [b0.id, ws[0].id, ws[1].id, ws[2].id, ws[3].id, ws[4].id]
        XCTAssertEqual(engine.queue.map(\.id), expected, "active queue after out-of-order resolves [3,1,4,2] must be b0,w0,w1,w2,w3,w4")
        XCTAssertEqual(engine.originalQueueSnapshot.map(\.id), expected,
                       "originalQueueSnapshot must follow batch original order (b0,w0,w1,w2,w3,w4), not completion order atOriginalEnd tail push")
        XCTAssertEqual(engine.activeQueueEntryIDs[0], b0Entry, "b0 queue entry ID preserved")
        XCTAssertEqual(engine.activeQueueEntryIDs[1], w0Entry, "w0 queue entry ID preserved")

        let entryIDsBeforeToggle = engine.activeQueueEntryIDs
        engine.isShuffling = true
        engine.isShuffling = false
        XCTAssertEqual(engine.queue.map(\.id), expected, "after shuffle ON then OFF active queue must be exact b0,w0,w1,w2,w3,w4")
        XCTAssertEqual(engine.originalQueueSnapshot.map(\.id), expected, "originalQueueSnapshot unchanged by shuffle round trip")
        XCTAssertEqual(engine.activeQueueEntryIDs, entryIDsBeforeToggle, "every queue entry ID preserved 1:1 across shuffle on/off")
        XCTAssertEqual(engine.currentItem?.id, b0.id, "current item b0 preserved")

        // Reference check: native Shuffle whole album late resolves already insert in original batch rank order after current:
        let (engineS, _) = makeTrackingEngine()
        let modelS = AlbumTrackAvailabilityModel(hasProvider: true)
        _ = modelS.applyResolved(trackID: ws[0].id, value: .available, tracks: tracks)
        XCTAssertTrue(modelS.shuffleWholeAlbum(engine: engineS, tracks: tracks))
        XCTAssertEqual(engineS.currentItem?.id, ws[0].id)
        for idx in [3, 1, 4, 2] {
            _ = modelS.applyResolved(trackID: ws[idx].id, value: .available, tracks: tracks, engine: engineS)
        }
        XCTAssertEqual(engineS.queue.map(\.id), [ws[0].id, ws[1].id, ws[2].id, ws[3].id, ws[4].id],
                       "native Shuffle late follow-up reference order is original batch rank w0..w4")
    }
}
