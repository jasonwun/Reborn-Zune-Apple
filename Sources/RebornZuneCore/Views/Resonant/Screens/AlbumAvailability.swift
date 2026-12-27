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
        tasks.removeAll()
        nextIndexToStart = 0
    }

    func start(
        tracks: [Music],
        provider: ((Music) async -> TrackAvailability)?,
        onResult: @escaping @MainActor (Music, TrackAvailability) -> Void
    ) {
        cancel()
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

    init(hasProvider: Bool = false) {
        self.hasProvider = hasProvider
    }

    func resetAvailability() {
        availabilityByTrackID = [:]
        pendingPlayTrackID = nil
    }

    func cancelPendingPlay() {
        pendingPlayTrackID = nil
    }

    func isMissing(_ trackID: String) -> Bool {
        availabilityByTrackID[trackID] == .missing
    }

    /// Tracks known to be resolved and not missing, preserving their original relative order.
    /// Unresolved (pending) tracks are not blindly placed into immediate bulk playback queues.
    func playableTracks(from tracks: [Music]) -> [Music] {
        guard hasProvider else { return tracks }
        return tracks.filter { availabilityByTrackID[$0.id].map { $0 != .missing } ?? false }
    }

    func canImmediatelyQueueTrack(_ trackID: String) -> Bool {
        guard hasProvider else { return true }
        return availabilityByTrackID[trackID].map { $0 != .missing } ?? false
    }

    func applyResolved(trackID: String, value: TrackAvailability, tracks: [Music]) -> AlbumPlaybackStart? {
        availabilityByTrackID[trackID] = value
        guard pendingPlayTrackID == trackID else { return nil }
        pendingPlayTrackID = nil
        guard value != .missing else { return nil }
        return makeStart(trackID: trackID, tracks: tracks)
    }

    func playDecision(for trackID: String, tracks: [Music]) -> AlbumPlayDecision {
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
        pendingPlayTrackID = nil
        return .start(start)
    }

    private func makeStart(trackID: String, tracks: [Music]) -> AlbumPlaybackStart? {
        let queue = playableTracks(from: tracks)
        guard let index = queue.firstIndex(where: { $0.id == trackID }) else { return nil }
        return AlbumPlaybackStart(queue: queue, startIndex: index)
    }
}
