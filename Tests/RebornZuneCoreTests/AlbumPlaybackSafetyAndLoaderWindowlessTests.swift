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
        var firstPath: String?
        func replaceItems(with urls: [URL]) { firstPath = urls.first?.path; replacedPaths.append(urls.map(\.path)) }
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
        box.resolveFirst()
        let allExited = await waitAsyncCond(.seconds(5)) {
            _ = box.resolveAllExceptFirst()
            return box.state().2 == 0
        }
        XCTAssertTrue(allExited, "all provider checks exited after resolving all gates")
        await loader.waitForWorkersToFinish()
        XCTAssertEqual(box.state().2, 0, "all provider checks exited after resolving final gate")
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
        let row = ResonantTrackRow(
            variant: .album, track: track,
            onPlay: {},
            onSelect: { received.append([]) },
            onSelectModifiers: { flags in received.append(flags) })
        XCTAssertNotNil(row.onSelectModifiers, "row exposes pointer-modifier selection callback for Album pointer layer")
        row.onSelectModifiers?(.command)
        row.onSelectModifiers?([.shift, .command])
        row.onSelectModifiers?([])
        XCTAssertEqual(received.count, 3)
        XCTAssertEqual(received[0], .command)
        XCTAssertEqual(received[1], [.shift, .command])
        XCTAssertEqual(received[2], [])
        XCTAssertEqual(ResonantTrackInteractionState.clickEvent(modifiers: received[0]), .commandClick)
        XCTAssertEqual(ResonantTrackInteractionState.clickEvent(modifiers: received[1]), .commandClick,
                       "Command+Shift click event rule: command maps to commandClick (shift alone is range)")
        XCTAssertEqual(ResonantTrackInteractionState.clickEvent(modifiers: [.shift]), .shiftClick)
    }
}
