import SwiftUI

struct UnderlineInput: View {
    let placeholder: String
    @Binding var text: String
    let style: ResonantTextStyle
    let focusesOnAppear: Bool
    let onSubmit: () -> Void
    @FocusState private var focused: Bool

    init(
        _ placeholder: String,
        text: Binding<String>,
        style: ResonantTextStyle = .display3,
        focusesOnAppear: Bool = true,
        onSubmit: @escaping () -> Void = {}
    ) {
        self.placeholder = placeholder
        _text = text
        self.style = style
        self.focusesOnAppear = focusesOnAppear
        self.onSubmit = onSubmit
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("", text: $text)
                .textFieldStyle(.plain)
                .resonantText(style, text: text)
                .tint(ResonantColors.accent)
                .focused($focused)
                .focusEffectDisabled()
                .accessibilityLabel(placeholder)
                .onSubmit(onSubmit)
                .overlay(alignment: .leading) {
                    if text.isEmpty {
                        ResonantText(placeholder, style: style, color: ResonantColors.ink3)
                            .allowsHitTesting(false)
                    }
                }
            Rectangle()
                .fill(focused ? ResonantColors.accent : ResonantColors.ink4)
                .frame(height: focused ? 2 : 1)
        }
        .onAppear {
            if focusesOnAppear { focused = true }
        }
    }
}

struct MacPlaylistNameSheet: View {
    let title: String
    let confirmation: String
    let initialName: String
    let onCancel: () -> Void
    let onConfirm: (String) -> Void

    @State private var name: String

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
        VStack(alignment: .leading, spacing: 24) {
            ResonantText(title, style: .labelS, color: ResonantColors.accent)
            UnderlineInput(
                "Playlist name",
                text: $name,
                onSubmit: submit
            )
            .accessibilityIdentifier("playlist-name-field")
            HStack {
                ResonantText("↵ ENTER TO CONFIRM · ESC TO CANCEL", style: .labelS, color: ResonantColors.ink3)
                Spacer()
                ResonantButton("Cancel", variant: .ghost, size: .s, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("playlist-name-cancel")
                ResonantButton(confirmation, variant: .primary, size: .s, action: submit)
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmedName.isEmpty)
                    .accessibilityIdentifier("playlist-name-confirm")
            }
        }
        .padding(32)
        .frame(width: 560)
        .background(ResonantColors.surfaceElevated)
        .resonantElevatedShadow()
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
    let trackCount: Int
    let onCancel: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ResonantText("DELETE PLAYLIST", style: .labelS, color: ResonantColors.accent)
            ResonantText("Delete “\(playlistName)”?", style: .display4)
            ResonantText(
                "\(trackCount) \(trackCount == 1 ? "track" : "tracks") will be removed from this list. The songs stay in your Library. You can undo for 8 seconds.",
                style: .bodyL,
                color: ResonantColors.ink2
            )
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                ResonantButton("Cancel", variant: .ghost, size: .s, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("playlist-delete-cancel")
                ResonantButton("Delete Playlist", variant: .primary, size: .s, role: .destructive, action: onDelete)
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("playlist-delete-confirm")
            }
        }
        .padding(32)
        .frame(width: 560)
        .background(ResonantColors.surfaceElevated)
        .resonantElevatedShadow()
        .onKeyPress(.escape) {
            onCancel()
            return .handled
        }
    }
}

struct PlaylistTrackPickerSheet: View {
    let loadTracks: () async -> [Music]
    let onCancel: () -> Void
    let onAdd: ([Music]) -> Void

    @State private var picker = TrackPickerState(tracks: [])
    @State private var isLoading = true

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                ResonantText("ADD TRACKS", style: .labelS, color: ResonantColors.accent)
                Spacer()
                ResonantText("\(picker.selectedTrackIDs.count) SELECTED", style: .labelS, color: ResonantColors.ink2)
            }
            UnderlineInput(
                "Filter by title, artist, or album",
                text: $picker.query,
                style: .title2
            )
            .accessibilityIdentifier("track-picker-search")
            if isLoading {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if picker.displayedTracks.isEmpty {
                ResonantText("No tracks match your filter.", style: .body, color: ResonantColors.ink2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(picker.displayedTracks) { track in
                            Button { picker.toggleSelection(for: track) } label: {
                                HStack(spacing: 12) {
                                    ResonantCheckbox(selected: picker.selectedTrackIDs.contains(track.id))
                                    ResonantText(track.title, style: .title3)
                                        .lineLimit(1)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    ResonantText(track.artist ?? track.albumArtist ?? "—", style: .labelS, color: ResonantColors.ink2)
                                        .lineLimit(1)
                                        .frame(width: 140, alignment: .leading)
                                }
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .resonantFocusable()
                            .resonantKeyboardActivation { picker.toggleSelection(for: track) }
                            .accessibilityIdentifier("track-picker-track-\(track.id)")
                            Rectangle().fill(ResonantColors.ink4).frame(height: 1)
                        }
                    }
                }
            }
            HStack {
                ResonantButton("Cancel", variant: .ghost, size: .s, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("track-picker-cancel")
                Spacer()
                ResonantButton("Add Selected Tracks", variant: .primary, size: .s) {
                    onAdd(picker.selectedTracks)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(picker.selectedTrackIDs.isEmpty)
                .accessibilityIdentifier("track-picker-confirm")
            }
        }
        .padding(32)
        .frame(width: 640, height: 560)
        .background(ResonantColors.surfaceElevated)
        .resonantElevatedShadow()
        .task {
            picker = TrackPickerState(tracks: await loadTracks())
            isLoading = false
        }
        .onKeyPress(.escape) {
            onCancel()
            return .handled
        }
    }
}

private struct ResonantCheckbox: View {
    let selected: Bool

    var body: some View {
        Rectangle()
            .fill(selected ? ResonantColors.accent : .clear)
            .frame(width: 16, height: 16)
            .overlay {
                Rectangle().strokeBorder(
                    selected ? ResonantColors.accent : ResonantColors.ink3,
                    lineWidth: 1
                )
            }
            .overlay {
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(ResonantColors.onAccent)
                }
            }
            .accessibilityHidden(true)
    }
}

struct MacPlaylistFeedback: View {
    let feedback: PlaylistFeedback
    let interaction: PlaylistInteractionState
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 12) {
            if feedback.isError {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundColor(ResonantColors.accent)
                    .accessibilityHidden(true)
            }
            ResonantText(feedback.message, style: .labelM, color: ResonantColors.ink)
                .lineLimit(2)
            if feedback.actionTitle != nil {
                ResonantButton("Undo ⌘Z", variant: .ghost, size: .s) {
                    interaction.performUndo()
                }
                .accessibilityIdentifier("playlist-toast-undo")
            }
            if feedback.isError {
                ResonantButton("Dismiss", variant: .ghost, size: .s) {
                    interaction.dismissFeedback(feedback.id)
                }
                .accessibilityIdentifier("playlist-toast-dismiss")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(minHeight: 48)
        .background(ResonantColors.surfaceElevated)
        .overlay(alignment: .leading) {
            Rectangle().fill(ResonantColors.accent).frame(width: 2)
        }
        .resonantElevatedShadow()
        .accessibilityIdentifier("playlist-toast")
        .onHover { hovering = $0 }
        .task(id: feedback.id) {
            guard let duration = feedback.duration else { return }
            var remaining = duration
            while remaining > 0 {
                do { try await Task.sleep(nanoseconds: 100_000_000) }
                catch { return }
                if !hovering { remaining -= 0.1 }
            }
            interaction.dismissFeedback(feedback.id)
        }
        .onAppear {
            AccessibilityNotification.Announcement(feedback.message).post()
        }
    }
}
