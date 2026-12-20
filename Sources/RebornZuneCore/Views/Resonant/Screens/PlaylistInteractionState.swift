import Foundation
import Observation

public struct CreatePlaylistRequest: Equatable {
    public let trackIDs: [String]
    public let opensAfterCreation: Bool

    public init(trackIDs: [String], opensAfterCreation: Bool) {
        self.trackIDs = trackIDs
        self.opensAfterCreation = opensAfterCreation
    }
}

public struct RenamePlaylistRequest: Equatable {
    public let playlistID: UUID
    public let currentName: String

    public init(playlistID: UUID, currentName: String) {
        self.playlistID = playlistID
        self.currentName = currentName
    }
}

public struct PlaylistFeedback: Identifiable, Equatable {
    public let id: UUID
    public let message: String
    public let duration: TimeInterval?
    public let actionTitle: String?
    public let isError: Bool

    init(id: UUID = UUID(), message: String, duration: TimeInterval?, actionTitle: String? = nil, isError: Bool = false) {
        self.id = id
        self.message = message
        self.duration = duration
        self.actionTitle = actionTitle
        self.isError = isError
    }
}

/// Menu, sheet, navigation, feedback, and undo state shared by macOS Playlist surfaces.
@MainActor
@Observable
public final class PlaylistInteractionState {
    public var createRequest: CreatePlaylistRequest?
    public var renameRequest: RenamePlaylistRequest?
    public var deletePlaylistID: UUID?
    public var trackPickerPlaylistID: UUID?
    public private(set) var feedback: PlaylistFeedback?
    @ObservationIgnored private var undoAction: (() -> Void)?

    public var addedFeedback: String? { feedback?.message }
    public var isPresentingSheet: Bool {
        createRequest != nil || renameRequest != nil || deletePlaylistID != nil || trackPickerPlaylistID != nil
    }

    public init() {}

    public func requestCreate(trackIDs: [String] = [], opensAfterCreation: Bool) {
        createRequest = CreatePlaylistRequest(
            trackIDs: trackIDs, opensAfterCreation: opensAfterCreation)
    }

    public func requestSaveUpNext(_ tracks: [Music]) {
        requestCreate(trackIDs: tracks.map(\.id), opensAfterCreation: false)
    }

    public func completeCreation(with playlistID: UUID, router: ResonantRouter) {
        let shouldOpen = createRequest?.opensAfterCreation == true
        createRequest = nil
        if shouldOpen { router.go(.playlist(playlistID.uuidString)) }
    }

    public func requestRename(playlistID: UUID, currentName: String) {
        renameRequest = RenamePlaylistRequest(playlistID: playlistID, currentName: currentName)
    }

    public func requestDeletion(playlistID: UUID) {
        deletePlaylistID = playlistID
    }

    public func completeDeletion(router: ResonantRouter) {
        let deletedID = deletePlaylistID
        deletePlaylistID = nil
        if router.route == .playlist(deletedID?.uuidString ?? "") {
            router.go(.playlists)
        }
    }

    public func requestTrackPicker(playlistID: UUID) {
        trackPickerPlaylistID = playlistID
    }

    public func cancelSheets() {
        createRequest = nil
        renameRequest = nil
        deletePlaylistID = nil
        trackPickerPlaylistID = nil
    }

    public func showCreationFeedback(to playlistName: String, trackCount: Int) {
        if trackCount > 0 {
            showAddedFeedback(to: playlistName)
        } else {
            showConfirmation("Created \(playlistName)")
        }
    }

    public func showAddedFeedback(to playlistName: String) {
        showConfirmation("Added to \(playlistName)")
    }

    public func showConfirmation(_ message: String) {
        undoAction = nil
        feedback = PlaylistFeedback(message: message, duration: 4)
    }

    public func showUndoableFeedback(_ message: String, undo: @escaping () -> Void) {
        undoAction = undo
        feedback = PlaylistFeedback(message: message, duration: 8, actionTitle: "Undo")
    }

    public func showError(_ message: String) {
        undoAction = nil
        feedback = PlaylistFeedback(message: message, duration: nil, isError: true)
    }

    @discardableResult
    public func performUndo() -> Bool {
        guard let undoAction else { return false }
        self.undoAction = nil
        feedback = nil
        undoAction()
        return true
    }

    public func clearFeedback(_ message: String) {
        guard feedback?.message == message else { return }
        dismissFeedback(feedback?.id)
    }

    public func dismissFeedback(_ id: UUID?) {
        guard feedback?.id == id else { return }
        feedback = nil
        undoAction = nil
    }
}
