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

enum AlbumQueueFollowUpMode: Equatable {
    case afterCurrent
    case appendEnd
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
    private(set) var followUpMode: AlbumQueueFollowUpMode?
    private var followUpTrackRanks: [String: Int] = [:]
    private var followUpPendingIDs: Set<String> = []
    private var lastModelStartedItemID: String?

    var hasProvider: Bool

    init(hasProvider: Bool = false) {
        self.hasProvider = hasProvider
    }

    func resetAvailability() {
        availabilityByTrackID = [:]
        cancelPendingPlay()
    }

    func cancelPendingPlay() {
        pendingPlayTrackID = nil
        followUpMode = nil
        followUpPendingIDs = []
        followUpTrackRanks = [:]
    }

    func noteModelStartedCurrentItem(_ id: String?) {
        lastModelStartedItemID = id
    }

    func noteExternalCurrentItem(_ id: String?) {
        if id != lastModelStartedItemID {
            pendingPlayTrackID = nil
            lastModelStartedItemID = id
        }
    }

    func isMissing(_ trackID: String) -> Bool {
        availabilityByTrackID[trackID] == .missing
    }

    /// Tracks known to be resolved and not missing, preserving their original relative order.
    /// Unresolved (pending) tracks are excluded from the immediate queue and reconciled as they resolve.
    func playableTracks(from tracks: [Music]) -> [Music] {
        guard hasProvider else { return tracks }
        return tracks.filter { availabilityByTrackID[$0.id].map { $0 != .missing } ?? false }
    }

    func canImmediatelyQueueTrack(_ trackID: String) -> Bool {
        guard hasProvider else { return true }
        return availabilityByTrackID[trackID].map { $0 != .missing } ?? false
    }

    private func unresolvedTrackIDs(in tracks: [Music]) -> Set<String> {
        guard hasProvider else { return [] }
        return Set(tracks.compactMap { availabilityByTrackID[$0.id] == nil ? $0.id : nil })
    }

    private func beginFollowUp(from tracks: [Music], mode: AlbumQueueFollowUpMode) {
        let pending = unresolvedTrackIDs(in: tracks)
        guard hasProvider, !pending.isEmpty else {
            followUpMode = nil
            followUpPendingIDs = []
            followUpTrackRanks = [:]
            return
        }
        followUpMode = mode
        followUpTrackRanks = Dictionary(uniqueKeysWithValues: tracks.map(\.id).enumerated().map { ($1, $0) })
        followUpPendingIDs = pending
    }

    static func followUpInsertIndex(
        queueIDs: [String],
        searchStart: Int,
        ranks: [String: Int],
        trackID: String,
        appendEnd: Bool
    ) -> Int {
        guard !appendEnd, let rank = ranks[trackID] else { return queueIDs.count }
        let lower = min(max(0, searchStart), queueIDs.count)
        var lastBatchPos: Int?
        for i in lower..<queueIDs.count {
            guard let itemRank = ranks[queueIDs[i]] else { continue }
            if itemRank > rank { return i }
            lastBatchPos = i
        }
        return lastBatchPos.map { $0 + 1 } ?? lower
    }

    @discardableResult
    func playWholeAlbum(engine: PlaybackEngine, tracks: [Music]) -> Bool {
        let queue = playableTracks(from: tracks)
        guard !queue.isEmpty else { return false }
        cancelPendingPlay()
        beginFollowUp(from: tracks, mode: .afterCurrent)
        engine.setQueue(queue)
        engine.play()
        noteModelStartedCurrentItem(engine.currentItem?.id)
        return true
    }

    @discardableResult
    func shuffleWholeAlbum(engine: PlaybackEngine, tracks: [Music]) -> Bool {
        let queue = playableTracks(from: tracks)
        guard !queue.isEmpty else { return false }
        cancelPendingPlay()
        beginFollowUp(from: tracks, mode: .afterCurrent)
        engine.shuffleArtist(queue)
        noteModelStartedCurrentItem(engine.currentItem?.id)
        return true
    }

    @discardableResult
    func addWholeAlbumToQueue(engine: PlaybackEngine, tracks: [Music]) -> Bool {
        let queue = playableTracks(from: tracks)
        guard !queue.isEmpty else { return false }
        beginFollowUp(from: tracks, mode: .appendEnd)
        engine.playLater(queue)
        return true
    }

    @discardableResult
    func playNextWholeAlbum(engine: PlaybackEngine, tracks: [Music]) -> Bool {
        let queue = playableTracks(from: tracks)
        guard !queue.isEmpty else { return false }
        beginFollowUp(from: tracks, mode: .afterCurrent)
        engine.playNext(queue)
        return true
    }

    func applyResolved(
        trackID: String,
        value: TrackAvailability,
        tracks: [Music],
        engine: PlaybackEngine? = nil,
        isRouteActive: Bool = true
    ) -> AlbumPlaybackStart? {
        guard isRouteActive else {
            cancelPendingPlay()
            return nil
        }
        if let engine {
            noteExternalCurrentItem(engine.currentItem?.id)
        }
        availabilityByTrackID[trackID] = value

        if pendingPlayTrackID == trackID {
            pendingPlayTrackID = nil
            guard value != .missing, let start = makeStart(trackID: trackID, tracks: tracks) else {
                followUpMode = nil
                followUpPendingIDs = []
                return nil
            }
            beginFollowUp(from: tracks, mode: .afterCurrent)
            lastModelStartedItemID = trackID
            return start
        }

        if let mode = followUpMode, followUpPendingIDs.remove(trackID) != nil {
            if value == .available, let engine, let track = tracks.first(where: { $0.id == trackID }) {
                let searchStart = engine.currentIndex.map { $0 + 1 } ?? 0
                let idx = Self.followUpInsertIndex(
                    queueIDs: engine.queue.map(\.id),
                    searchStart: searchStart,
                    ranks: followUpTrackRanks,
                    trackID: trackID,
                    appendEnd: mode == .appendEnd)
                engine.insertUpcomingBatch([track], atQueueIndex: idx)
            }
        }
        return nil
    }

    func playDecision(for trackID: String, tracks: [Music]) -> AlbumPlayDecision {
        guard hasProvider else {
            guard tracks.contains(where: { $0.id == trackID }) else { return .doNotPlay }
            return start(trackID: trackID, tracks: tracks)
        }
        guard let availability = availabilityByTrackID[trackID] else {
            followUpMode = nil
            followUpPendingIDs = []
            pendingPlayTrackID = trackID
            return .deferUntilAvailable
        }
        guard availability != .missing else { return .doNotPlay }
        return start(trackID: trackID, tracks: tracks)
    }

    private func start(trackID: String, tracks: [Music]) -> AlbumPlayDecision {
        guard let start = makeStart(trackID: trackID, tracks: tracks) else { return .doNotPlay }
        beginFollowUp(from: tracks, mode: .afterCurrent)
        lastModelStartedItemID = trackID
        pendingPlayTrackID = nil
        return .start(start)
    }

    private func makeStart(trackID: String, tracks: [Music]) -> AlbumPlaybackStart? {
        let queue = playableTracks(from: tracks)
        guard let index = queue.firstIndex(where: { $0.id == trackID }) else { return nil }
        return AlbumPlaybackStart(queue: queue, startIndex: index)
    }
}
