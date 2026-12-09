import SwiftUI

struct MacPlaylistNameSheet: View {
    let title: String
    let confirmation: String
    let initialName: String
    let onCancel: () -> Void
    let onConfirm: (String) -> Void

    @State private var name: String
    @FocusState private var focused: Bool

    init(title: String, confirmation: String, initialName: String = "",
         onCancel: @escaping () -> Void, onConfirm: @escaping (String) -> Void) {
        self.title = title
        self.confirmation = confirmation
        self.initialName = initialName
        self.onCancel = onCancel
        self.onConfirm = onConfirm
        _name = State(initialValue: initialName)
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        sheetBackground {
            VStack(alignment: .leading, spacing: 24) {
                ResonantText(title, style: .labelS, color: ResonantColors.accent)
                TextField("Playlist name", text: $name)
                    .textFieldStyle(.plain)
                    .resonantText(.display3, text: name)
                    .focused($focused)
                    .accessibilityIdentifier("playlist-name-field")
                    .onSubmit(submit)
                Rectangle().fill(focused ? ResonantColors.accent : ResonantColors.ink4)
                    .frame(height: 1)
                HStack {
                    ResonantText("↵ ENTER TO CONFIRM · ESC TO CANCEL", style: .labelS, color: ResonantColors.ink3)
                    Spacer()
                    Button("Cancel", action: onCancel)
                        .buttonStyle(.resonant(.ghost, size: .s))
                        .accessibilityIdentifier("playlist-name-cancel")
                    Button(confirmation, action: submit)
                        .buttonStyle(.resonant(.primary, size: .s))
                        .disabled(trimmedName.isEmpty)
                        .accessibilityIdentifier("playlist-name-confirm")
                }
            }
            .padding(32)
            .frame(width: 560)
            .background(ResonantColors.surfaceElevated)
        }
        .onAppear { focused = true }
        .onKeyPress(.escape) {
            onCancel()
            return .handled
        }
    }

    private func submit() {
        guard !trimmedName.isEmpty else { return }
        onConfirm(trimmedName)
    }
}

struct MacDeletePlaylistSheet: View {
    let playlistName: String
    let onCancel: () -> Void
    let onDelete: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        sheetBackground {
            VStack(alignment: .leading, spacing: 20) {
                ResonantText("DELETE PLAYLIST", style: .labelS, color: ResonantColors.accent)
                ResonantText("Delete “\(playlistName)”?", style: .display4)
                ResonantText("Only this Playlist and its entries will be deleted. Your Library audio files will not be deleted.", style: .bodyL, color: ResonantColors.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer()
                    Button("Cancel", action: onCancel)
                        .buttonStyle(.resonant(.ghost, size: .s))
                        .accessibilityIdentifier("playlist-delete-cancel")
                    Button("Delete Playlist", role: .destructive, action: onDelete)
                        .buttonStyle(.resonant(.primary, size: .s))
                        .accessibilityIdentifier("playlist-delete-confirm")
                }
            }
            .padding(32)
            .frame(width: 520)
            .background(ResonantColors.surfaceElevated)
            .focusable()
            .focused($focused)
        }
        .onAppear { focused = true }
        .onKeyPress(.escape) {
            onCancel()
            return .handled
        }
    }
}

struct MacPlaylistPicker: View {
    let loadTracks: () async -> [Music]
    let onCancel: () -> Void
    let onAdd: ([Music]) -> Void

    @State private var picker = PlaylistPickerState(tracks: [])
    @State private var isLoading = true
    @FocusState private var focused: Bool

    var body: some View {
        sheetBackground {
            VStack(alignment: .leading, spacing: 16) {
                ResonantText("ADD TRACKS", style: .labelS, color: ResonantColors.accent)
                TextField("Search title, artist, or album", text: $picker.query)
                    .textFieldStyle(.plain)
                    .resonantText(.title2, text: picker.query)
                    .focused($focused)
                    .accessibilityIdentifier("playlist-picker-search")
                ResonantText("\(picker.selectedTrackIDs.count) SELECTED", style: .labelS, color: ResonantColors.ink2)
                if isLoading {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if picker.displayedTracks.isEmpty {
                    ResonantText("No Tracks match your search.", style: .body, color: ResonantColors.ink2)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(picker.displayedTracks) { track in
                                Button { picker.toggleSelection(for: track) } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: picker.selectedTrackIDs.contains(track.id)
                                              ? "checkmark.square.fill" : "square")
                                            .foregroundColor(ResonantColors.accent)
                                        ResonantText(track.title, style: .title3)
                                            .lineLimit(1)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        ResonantText(track.artist ?? track.albumArtist ?? "—", style: .labelS, color: ResonantColors.ink2)
                                            .lineLimit(1)
                                            .frame(width: 140, alignment: .leading)
                                        ResonantText(track.albumTitle ?? "—", style: .labelS, color: ResonantColors.ink2)
                                            .lineLimit(1)
                                            .frame(width: 160, alignment: .leading)
                                    }
                                    .padding(.vertical, 10)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("playlist-picker-track-\(track.id)")
                                Divider().overlay(ResonantColors.ink4)
                            }
                        }
                    }
                }
                HStack {
                    Button("Cancel", action: onCancel)
                        .buttonStyle(.resonant(.ghost, size: .s))
                        .accessibilityIdentifier("playlist-picker-cancel")
                    Spacer()
                    Button("Add Selected Tracks") { onAdd(picker.selectedTracks) }
                        .buttonStyle(.resonant(.primary, size: .s))
                        .disabled(picker.selectedTrackIDs.isEmpty)
                        .accessibilityIdentifier("playlist-picker-confirm")
                }
            }
            .padding(28)
            .frame(width: 760, height: 580)
            .background(ResonantColors.surfaceElevated)
        }
        .task {
            picker = PlaylistPickerState(tracks: await loadTracks())
            isLoading = false
            focused = true
        }
        .onKeyPress(.escape) {
            onCancel()
            return .handled
        }
    }
}

struct MacPlaylistFeedback: View {
    let message: String

    var body: some View {
        ResonantText(message, style: .labelM, color: ResonantColors.ink)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(ResonantColors.surfaceElevated)
            .overlay(alignment: .leading) {
                Rectangle().fill(ResonantColors.accent).frame(width: 2)
            }
            .shadow(radius: 12)
            .accessibilityIdentifier("playlist-added-feedback")
            .allowsHitTesting(false)
    }
}

private func sheetBackground<Content: View>(@ViewBuilder content: () -> Content) -> some View {
    ZStack {
        ResonantColors.scrimModal.ignoresSafeArea()
        content().shadow(color: .black.opacity(0.35), radius: 30, y: 16)
    }
}
