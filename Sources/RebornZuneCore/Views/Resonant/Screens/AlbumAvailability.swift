import Foundation
import Observation

struct AlbumPlaybackStart: Equatable {
    let queue: [Music]
    let startIndex: Int
}

enum AlbumPlayDecision: Equatable {
    case start(AlbumPlaybackStart)
    case deferUntilAvailable
    case doNotPlay
}

private struct FollowUpOccurrence {
    let rank: Int
    let track: Music
}

private struct FollowUpBatch {
    enum Placement {
        case afterCurrentQueueItems
        case ownBlock
    }

    let queueGeneration: Int
    let placement: Placement
    var presentRanks: [UUID: Int]
    var remaining: [FollowUpOccurrence]
    let fallbackAtQueueEnd: Bool
    let insertAtOriginalEnd: Bool
}

@MainActor
final class TrackAvailabilityLoader {
    static let defaultMaxConcurrent = 8

    private var tasks: [Task<Void, Never>] = []
    private var nextIndexToStart = 0
    private var generation: UInt = 0
    private let maxConcurrent: Int

    init(maxConcurrent: Int = TrackAvailabilityLoader.defaultMaxConcurrent) {
        self.maxConcurrent = max(1, maxConcurrent)
    }

    func cancel() {
        generation &+= 1
        for task in tasks { task.cancel() }
        nextIndexToStart = 0
    }

    func waitForWorkersToFinish() async {
        let running = tasks
        for task in running { await task.value }
    }

    func start(
        tracks: [Music],
        provider: ((Music) async -> TrackAvailability)?,
        onResult: @escaping @MainActor (Music, TrackAvailability) -> Void
    ) {
        cancel()
        tasks.removeAll()
        guard let provider, !tracks.isEmpty else { return }
        let runGeneration = generation
        let workerCount = min(maxConcurrent, tracks.count)
        for _ in 0..<workerCount {
            let task = Task { @MainActor in
                while !Task.isCancelled {
                    guard self.generation == runGeneration else { return }
                    let index = self.nextIndexToStart
                    guard index < tracks.count else { return }
                    self.nextIndexToStart = index + 1
                    let track = tracks[index]
                    let value = await provider(track)
                    if Task.isCancelled || self.generation != runGeneration { return }
                    onResult(track, value)
                }
            }
            tasks.append(task)
        }
    }
}

@MainActor
@Observable
final class AlbumTrackAvailabilityModel {
    private(set) var availabilityByTrackID: [String: TrackAvailability] = [:]
    private(set) var pendingPlayTrackID: String?

    var hasProvider: Bool

    private var followUpBatches: [FollowUpBatch] = []
    private var currentContextTracks: [Music] = []
    private var lastModelStartedItemID: String?
    private var pendingPlayBaselineState: PlaybackState?

    var activeFollowUpBatchCount: Int { followUpBatches.count }

    init(hasProvider: Bool = false) {
        self.hasProvider = hasProvider
    }

    func resetAvailability() {
        availabilityByTrackID = [:]
        cancelPendingPlay()
    }

    func cancelPendingPlay() {
        pendingPlayTrackID = nil
        pendingPlayBaselineState = nil
        followUpBatches.removeAll()
    }

    func noteModelStartedCurrentItem(_ id: String?) {
        lastModelStartedItemID = id
    }

    func noteDeferredPlayBaseline(currentItemID: String?, state: PlaybackState) {
        lastModelStartedItemID = currentItemID
        pendingPlayBaselineState = state
    }

    func noteExternalCurrentItem(_ id: String?) {
        if id != lastModelStartedItemID {
            pendingPlayTrackID = nil
            pendingPlayBaselineState = nil
            lastModelStartedItemID = id
        }
    }

    func noteEngineStateChanged(_ state: PlaybackState) {
        if pendingPlayTrackID != nil, (state == .paused || state == .stopped) {
            pendingPlayTrackID = nil
            pendingPlayBaselineState = nil
        }
    }

    private func pruneStaleBatches(queueGeneration: Int) {
        followUpBatches.removeAll { $0.queueGeneration != queueGeneration }
    }

    func isMissing(_ trackID: String) -> Bool {
        availabilityByTrackID[trackID] == .missing
    }

    /// Tracks known to be resolved and not missing (`.available` or `.unknown`), preserving original relative order.
    func playableTracks(from tracks: [Music]) -> [Music] {
        guard hasProvider else { return tracks }
        return tracks.filter { availabilityByTrackID[$0.id].map { $0 != .missing } ?? false }
    }

    func canImmediatelyQueueTrack(_ trackID: String) -> Bool {
        guard hasProvider else { return true }
        return availabilityByTrackID[trackID].map { $0 != .missing } ?? false
    }

    private func isUnresolved(_ track: Music) -> Bool {
        hasProvider && availabilityByTrackID[track.id] == nil
    }

    private func makeBatch(
        from tracks: [Music],
        engine: PlaybackEngine,
        placement: FollowUpBatch.Placement,
        initialEntryIDs: [UUID],
        fallbackAtQueueEnd: Bool,
        insertAtOriginalEnd: Bool
    ) -> FollowUpBatch? {
        let pendingOccurrences = tracks.enumerated().compactMap { offset, track -> FollowUpOccurrence? in
            isUnresolved(track) ? FollowUpOccurrence(rank: offset, track: track) : nil
        }
        guard !pendingOccurrences.isEmpty else { return nil }
        let queueIDs = engine.activeQueueEntryIDs
        let queueItems = engine.queue
        var presentRanks: [UUID: Int] = [:]
        var usedIndices = Set<Int>()
        for entryID in initialEntryIDs {
            guard let pos = queueIDs.firstIndex(of: entryID), pos < queueItems.count else { continue }
            let item = queueItems[pos]
            if let idx = tracks.indices.first(where: { !usedIndices.contains($0) && tracks[$0].id == item.id }) {
                presentRanks[entryID] = idx
                usedIndices.insert(idx)
            }
        }
        return FollowUpBatch(
            queueGeneration: engine.queueGeneration,
            placement: placement,
            presentRanks: presentRanks,
            remaining: pendingOccurrences.sorted { $0.rank < $1.rank },
            fallbackAtQueueEnd: fallbackAtQueueEnd,
            insertAtOriginalEnd: insertAtOriginalEnd)
    }

    private func registerBatch(_ batch: FollowUpBatch?) {
        guard let batch else { return }
        followUpBatches.append(batch)
    }

    private func queueIndexForInsertion(in batch: FollowUpBatch, occ: FollowUpOccurrence, engine: PlaybackEngine) -> Int {
        let ids = engine.activeQueueEntryIDs
        let currentPos = engine.currentIndex ?? -1
        var candidatePositions: [Int] = []
        for (p, id) in ids.enumerated() {
            guard batch.presentRanks[id] != nil else { continue }
            if batch.placement == .afterCurrentQueueItems, p <= currentPos { continue }
            candidatePositions.append(p)
        }
        var lastP: Int?
        for p in candidatePositions {
            guard let itemRank = batch.presentRanks[ids[p]] else { continue }
            if itemRank > occ.rank { return min(p, engine.queue.count) }
            lastP = p
        }
        if let lastP {
            return min(lastP + 1, engine.queue.count)
        }
        return batch.fallbackAtQueueEnd
            ? engine.queue.count
            : min(max(0, currentPos + 1), engine.queue.count)
    }

    private func insertFollowUps(
        _ occurrences: [FollowUpOccurrence],
        batchIndex: Int,
        engine: PlaybackEngine
    ) {
        guard batchIndex < followUpBatches.count else { return }
        var batch = followUpBatches[batchIndex]
        for occ in occurrences.sorted(by: { $0.rank < $1.rank }) {
            let idx = queueIndexForInsertion(in: batch, occ: occ, engine: engine)
            let newIDs = engine.insertUpcomingBatch(
                [occ.track], atQueueIndex: idx, atOriginalEnd: batch.insertAtOriginalEnd)
            if let firstID = newIDs.first {
                batch.presentRanks[firstID] = occ.rank
            }
        }
        followUpBatches[batchIndex] = batch
    }

    private func makeStart(trackID: String, tracks: [Music]) -> AlbumPlaybackStart? {
        let queue = playableTracks(from: tracks)
        guard let index = queue.firstIndex(where: { $0.id == trackID }) else { return nil }
        return AlbumPlaybackStart(queue: queue, startIndex: index)
    }

    @discardableResult
    func playWholeAlbum(engine: PlaybackEngine, tracks: [Music]) -> Bool {
        currentContextTracks = tracks
        let queue = playableTracks(from: tracks)
        guard !queue.isEmpty else { return false }
        cancelPendingPlay()
        engine.setQueue(queue)
        engine.play()
        noteModelStartedCurrentItem(engine.currentItem?.id)
        registerBatch(makeBatch(
            from: tracks, engine: engine, placement: .afterCurrentQueueItems,
            initialEntryIDs: engine.activeQueueEntryIDs, fallbackAtQueueEnd: false, insertAtOriginalEnd: false))
        return true
    }

    @discardableResult
    func shuffleWholeAlbum(engine: PlaybackEngine, tracks: [Music]) -> Bool {
        currentContextTracks = tracks
        let queue = playableTracks(from: tracks)
        guard !queue.isEmpty else { return false }
        cancelPendingPlay()
        engine.shuffleArtist(queue)
        noteModelStartedCurrentItem(engine.currentItem?.id)
        registerBatch(makeBatch(
            from: tracks, engine: engine, placement: .afterCurrentQueueItems,
            initialEntryIDs: engine.activeQueueEntryIDs, fallbackAtQueueEnd: false, insertAtOriginalEnd: false))
        return true
    }

    @discardableResult
    func addWholeAlbumToQueue(engine: PlaybackEngine, tracks: [Music]) -> Bool {
        currentContextTracks = tracks
        let queue = playableTracks(from: tracks)
        guard !queue.isEmpty else { return false }
        engine.playLater(queue)
        let endIdx = engine.activeQueueEntryIDs.count - queue.count
        let newIDs = Array(engine.activeQueueEntryIDs[endIdx...])
        registerBatch(makeBatch(
            from: tracks, engine: engine, placement: .ownBlock,
            initialEntryIDs: newIDs, fallbackAtQueueEnd: true, insertAtOriginalEnd: true))
        return true
    }

    @discardableResult
    func playNextWholeAlbum(engine: PlaybackEngine, tracks: [Music]) -> Bool {
        currentContextTracks = tracks
        let queue = playableTracks(from: tracks)
        guard !queue.isEmpty else { return false }
        let startIdx = engine.currentIndex.map { $0 + 1 } ?? 0
        engine.playNext(queue)
        let endIdx = startIdx + queue.count
        let newIDs = Array(engine.activeQueueEntryIDs[startIdx..<min(endIdx, engine.activeQueueEntryIDs.count)])
        registerBatch(makeBatch(
            from: tracks, engine: engine, placement: .ownBlock,
            initialEntryIDs: newIDs, fallbackAtQueueEnd: false, insertAtOriginalEnd: false))
        return true
    }

    /// Called after the caller executes an immediate `.start` via `engine.setQueue` + `engine.play()`
    /// so follow-up block references the new queue generation and its entry IDs.
    func noteImmediateStartExecuted(engine: PlaybackEngine, tracks: [Music]? = nil) {
        if let tracks { currentContextTracks = tracks }
        followUpBatches.removeAll()
        registerBatch(makeBatch(
            from: currentContextTracks, engine: engine, placement: .afterCurrentQueueItems,
            initialEntryIDs: engine.activeQueueEntryIDs, fallbackAtQueueEnd: false, insertAtOriginalEnd: false))
    }

    func applyResolved(
        trackID: String,
        value: TrackAvailability,
        tracks: [Music],
        engine: PlaybackEngine? = nil,
        isRouteActive: Bool = true
    ) -> AlbumPlaybackStart? {
        currentContextTracks = tracks
        guard isRouteActive else {
            cancelPendingPlay()
            return nil
        }
        if let engine {
            pruneStaleBatches(queueGeneration: engine.queueGeneration)
            noteExternalCurrentItem(engine.currentItem?.id)
            if pendingPlayTrackID != nil,
               let baseline = pendingPlayBaselineState,
               engine.state != baseline,
               engine.state == .paused || engine.state == .stopped {
                pendingPlayTrackID = nil
                pendingPlayBaselineState = nil
            }
        }
        availabilityByTrackID[trackID] = value

        var immediateStart: AlbumPlaybackStart?
        if pendingPlayTrackID == trackID {
            pendingPlayTrackID = nil
            pendingPlayBaselineState = nil
            if value != .missing, let start = makeStart(trackID: trackID, tracks: tracks) {
                lastModelStartedItemID = trackID
                immediateStart = start
            }
        }

        if let engine {
            for i in followUpBatches.indices {
                let batch = followUpBatches[i]
                guard batch.queueGeneration == engine.queueGeneration else { continue }
                let matching = batch.remaining.filter { $0.track.id == trackID }
                guard !matching.isEmpty else { continue }
                followUpBatches[i].remaining.removeAll { $0.track.id == trackID }
                if value != .missing {
                    insertFollowUps(matching, batchIndex: i, engine: engine)
                }
            }
        }
        return immediateStart
    }

    func playDecision(for trackID: String, tracks: [Music]) -> AlbumPlayDecision {
        currentContextTracks = tracks
        guard hasProvider else {
            guard tracks.contains(where: { $0.id == trackID }) else { return .doNotPlay }
            return start(trackID: trackID, tracks: tracks)
        }
        guard let availability = availabilityByTrackID[trackID] else {
            pendingPlayTrackID = trackID
            return .deferUntilAvailable
        }
        guard availability != .missing else { return .doNotPlay }
        return start(trackID: trackID, tracks: tracks)
    }

    private func start(trackID: String, tracks: [Music]) -> AlbumPlayDecision {
        guard let start = makeStart(trackID: trackID, tracks: tracks) else { return .doNotPlay }
        pendingPlayBaselineState = nil
        lastModelStartedItemID = trackID
        pendingPlayTrackID = nil
        return .start(start)
    }
}
