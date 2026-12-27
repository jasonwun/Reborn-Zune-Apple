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
    private var tasks: [Task<Void, Never>] = []

    func cancel() {
        for task in tasks { task.cancel() }
        tasks.removeAll()
    }

    func start(
        tracks: [Music],
        provider: ((Music) async -> TrackAvailability)?,
        onResult: @escaping @MainActor (Music, TrackAvailability) -> Void
    ) {
        cancel()
        guard let provider else { return }
        for track in tracks {
            let task = Task { @MainActor in
                if Task.isCancelled { return }
                let value = await provider(track)
                if Task.isCancelled { return }
                onResult(track, value)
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
    }

    func isMissing(_ trackID: String) -> Bool {
        availabilityByTrackID[trackID] == .missing
    }

    func playableTracks(from tracks: [Music]) -> [Music] {
        guard hasProvider else { return tracks }
        return tracks.filter { !isMissing($0.id) }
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
            guard let index = tracks.firstIndex(where: { $0.id == trackID }) else { return .doNotPlay }
            return .start(AlbumPlaybackStart(queue: tracks, startIndex: index))
        }
        guard let availability = availabilityByTrackID[trackID] else {
            pendingPlayTrackID = trackID
            return .deferUntilAvailable
        }
        guard availability != .missing, let start = makeStart(trackID: trackID, tracks: tracks) else {
            return .doNotPlay
        }
        return .start(start)
    }

    private func makeStart(trackID: String, tracks: [Music]) -> AlbumPlaybackStart? {
        let queue = playableTracks(from: tracks)
        guard let index = queue.firstIndex(where: { $0.id == trackID }) else { return nil }
        return AlbumPlaybackStart(queue: queue, startIndex: index)
    }
}
