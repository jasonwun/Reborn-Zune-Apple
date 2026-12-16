import AppKit
import SwiftUI

public struct ResonantTrackInteractionState: Equatable, Sendable {
    public enum Event: Sendable {
        case singleClick
        case doubleClick
        case returnKey
    }

    public enum Action: Equatable, Sendable {
        case select
        case play
    }

    public private(set) var selectedTrackID: String?

    public init(selectedTrackID: String? = nil) {
        self.selectedTrackID = selectedTrackID
    }

    @discardableResult
    public mutating func handle(_ event: Event, trackID: String) -> Action {
        selectedTrackID = trackID
        switch event {
        case .singleClick: return .select
        case .doubleClick, .returnKey: return .play
        }
    }
}

public struct ResonantTrackRow: View {
    public enum TrailingMetadata: Sendable, Equatable {
        case album
    }

    public enum Variant: Sendable {
        case album
        case playlist
        case artist
        case search
        case upNext

        public var rowHeight: CGFloat {
            self == .upNext ? 44 : 56
        }

        public func rowHeight(windowWidth: CGFloat) -> CGFloat {
            self == .album && windowWidth < 1000 ? 44 : rowHeight
        }

        public var coverSize: CGFloat? {
            switch self {
            case .playlist, .upNext: 40
            case .artist: 40
            case .search: 48
            case .album: nil
            }
        }

        var titleStyle: ResonantTextStyle {
            self == .upNext ? .title3 : .title2
        }

        var showsDragHandle: Bool {
            self == .playlist || self == .upNext
        }

        public var trailingMetadata: TrailingMetadata? {
            switch self {
            case .playlist, .artist: .album
            case .album, .search, .upNext: nil
            }
        }
    }

    public enum Palette: Sendable {
        case standard
        case onArt

        func title(playing: Bool, disabled: Bool) -> ResonantColorValue {
            if disabled { return disabledColor }
            if playing { return .accent }
            return self == .onArt ? ResonantColorTokens.OnArt.v100 : .ink
        }

        func secondary(disabled: Bool) -> ResonantColorValue {
            if disabled { return disabledColor }
            return self == .onArt ? ResonantColorTokens.OnArt.v72 : .ink2
        }

        func duration(disabled: Bool) -> ResonantColorValue {
            if disabled { return disabledColor }
            return self == .onArt ? ResonantColorTokens.OnArt.v55 : .ink3
        }

        var disabledColor: ResonantColorValue {
            self == .onArt ? ResonantColorTokens.OnArt.v40 : .ink3
        }

        var divider: ResonantColorValue {
            self == .onArt ? ResonantColorTokens.OnArt.v12 : .ink4
        }

        var hoverBackground: ResonantColorValue {
            self == .onArt ? ResonantColorTokens.OnArt.v05 : .surfaceHover
        }
    }

    let variant: Variant
    let palette: Palette
    let number: Int?
    let track: Music
    let coverEntry: CoverArt.Entry?
    let playing: Bool
    let selected: Bool
    let disabled: Bool
    let playlistActions: PlaylistActions?
    let onPlay: (() -> Void)?
    let onSelect: (() -> Void)?
    let onPlayNext: () -> Void
    let onPlayLater: () -> Void
    let onRemove: (() -> Void)?
    let revealsActions: Bool

    @State private var hovering = false
    @FocusState private var focused: Bool
    @FocusState private var removeFocused: Bool
    @Environment(\.resonantWindowSize) private var windowSize

    private var resolvedRowHeight: CGFloat {
        variant.rowHeight(windowWidth: windowSize.width)
    }

    public init(
        variant: Variant,
        palette: Palette = .standard,
        number: Int? = nil,
        track: Music,
        coverEntry: CoverArt.Entry? = nil,
        playing: Bool = false,
        selected: Bool = false,
        disabled: Bool = false,
        playlistActions: PlaylistActions? = nil,
        onPlay: (() -> Void)? = nil,
        onSelect: (() -> Void)? = nil,
        onPlayNext: @escaping () -> Void = {},
        onPlayLater: @escaping () -> Void = {},
        onRemove: (() -> Void)? = nil,
        revealsActions: Bool = false
    ) {
        self.variant = variant
        self.palette = palette
        self.number = number
        self.track = track
        self.coverEntry = coverEntry
        self.playing = playing
        self.selected = selected
        self.disabled = disabled
        self.playlistActions = playlistActions
        self.onPlay = onPlay
        self.onSelect = onSelect
        self.onPlayNext = onPlayNext
        self.onPlayLater = onPlayLater
        self.onRemove = onRemove
        self.revealsActions = revealsActions
    }

    public static func horizontalInset(hovering: Bool) -> CGFloat { 0 }
    public static let contentLeadingInset: CGFloat = 8

    private var showsActions: Bool { hovering || selected || focused || removeFocused || revealsActions }
    private var titleColor: Color {
        palette.title(playing: playing, disabled: disabled).color
    }

    public var body: some View {
        HStack(spacing: 12) {
            leading
            if let coverSize = variant.coverSize {
                artwork
                    .frame(width: coverSize, height: coverSize)
            }
            VStack(alignment: .leading, spacing: 2) {
                ResonantText(track.title, style: variant.titleStyle, color: titleColor)
                    .lineLimit(1)
                if variant != .album {
                    ResonantText(artistLine, style: .labelS, color: palette.secondary(disabled: disabled).color)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if variant.trailingMetadata == .album {
                ResonantText(track.albumTitle ?? "—", style: .labelS, color: palette.secondary(disabled: disabled).color)
                    .lineLimit(1)
                    .frame(maxWidth: 180, alignment: .leading)
            }
            if disabled {
                ResonantText("MISSING", style: .labelS, color: palette.disabledColor.color)
            }
            ResonantText(ResonantSynth.runtime(seconds: track.duration), style: .numeric, color: palette.duration(disabled: disabled).color)
                .fixedSize()
            actions
        }
        .padding(.horizontal, Self.horizontalInset(hovering: hovering))
        .padding(.leading, variant == .search ? 0 : Self.contentLeadingInset)
        .frame(minHeight: resolvedRowHeight)
        .background(selected ? ResonantColors.surfaceElevated : hovering ? palette.hoverBackground.color : .clear)
        .overlay(alignment: .leading) {
            if selected {
                Rectangle().fill(ResonantColors.accent).frame(width: 2)
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(palette.divider.color).frame(height: 0.5)
        }
        .contentShape(Rectangle())
        .disabled(disabled)
        .modifier(ResonantTrackRowTapBehavior(onPlay: onPlay, onSelect: onSelect))
        .onHover { hovering = $0 }
        .modifier(ResonantTrackRowFocus(enabled: variant != .upNext, focused: $focused))
        .resonantKeyboardActivation(keys: [.return], action: onPlay)
        .contextMenu { menuItems }
        .accessibilityElement(children: variant == .upNext && onRemove != nil ? .contain : .combine)
        .accessibilityLabel("\(track.title), \(artistLine), \(ResonantSynth.runtime(seconds: track.duration))")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help("\(track.title) — \(artistLine)")
        .animation(.easeInOut(duration: 0.14), value: hovering)
    }

    @ViewBuilder
    private var leading: some View {
        if variant.showsDragHandle {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 12))
                .foregroundColor(palette.duration(disabled: disabled).color)
                .frame(width: 20)
        } else if variant != .search {
            ZStack {
                if playing {
                    ResonantPlayingIndicator()
                } else if let number {
                    ResonantText(String(format: "%02d", number), style: .numeric, color: palette.duration(disabled: disabled).color)
                }
            }
            .frame(width: 28, alignment: .leading)
        }
    }

    @ViewBuilder
    private var artwork: some View {
        if let data = track.artworkData, let image = NSImage(data: data) {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
                .clipped()
        } else {
            CoverArt(entry: coverEntry ?? CoverArt.Entry(
                seed: track.albumTitle ?? track.title,
                palette: ResonantSynth.palette(for: track.albumTitle ?? track.title),
                monogram: ResonantSynth.monogram(for: track.albumTitle ?? track.title),
                catalogTag: nil
            ))
        }
    }

    @ViewBuilder
    private var actions: some View {
        if variant == .upNext, let onRemove {
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(palette.secondary(disabled: disabled).color)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .resonantFocusable(focused: $removeFocused)
            .resonantKeyboardActivation(action: onRemove)
            .opacity(showsActions ? 1 : 0)
            .allowsHitTesting(showsActions)
            .accessibilityLabel("Remove \(track.title) from Up Next")
            .accessibilityIdentifier("up-next-remove-\(track.id)")
        } else if variant == .playlist {
            Menu { menuItems } label: {
                Text("⋯")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(ResonantColors.ink2)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .opacity(showsActions ? 1 : 0)
            .allowsHitTesting(showsActions)
            .accessibilityIdentifier("playlist-entry-actions-menu")
        } else if let playlistActions {
            TrackPlaylistMenu(
                actions: playlistActions,
                tracks: [track],
                hover: showsActions,
                onPlayNext: onPlayNext,
                onPlayLater: onPlayLater
            )
        } else if variant != .upNext {
            QueueHoverMenu(onPlayNext: onPlayNext, onPlayLater: onPlayLater)
                .opacity(showsActions ? 1 : 0)
                .allowsHitTesting(showsActions)
        }
    }

    @ViewBuilder
    private var menuItems: some View {
        QueueActionButtons(onPlayNext: onPlayNext, onPlayLater: onPlayLater)
        if playlistActions != nil || onRemove != nil { Divider() }
        if let playlistActions {
            AddToPlaylistMenu(actions: playlistActions, tracks: [track])
        }
        if let onRemove {
            if playlistActions != nil { Divider() }
            Button("Remove from Playlist", action: onRemove)
        }
    }

    private var artistLine: String {
        switch variant {
        case .search:
            [track.artist, track.albumTitle].compactMap { $0 }.joined(separator: " · ")
        default:
            track.albumArtist ?? track.artist ?? "Unknown Artist"
        }
    }
}

private struct ResonantTrackRowFocus: ViewModifier {
    let enabled: Bool
    let focused: FocusState<Bool>.Binding

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content.resonantFocusable(focused: focused)
        } else {
            content
        }
    }
}

private struct ResonantTrackRowTapBehavior: ViewModifier {
    let onPlay: (() -> Void)?
    let onSelect: (() -> Void)?

    @ViewBuilder
    func body(content: Content) -> some View {
        content
            .onTapGesture(count: 2) { onPlay?() }
            .onTapGesture { onSelect?() }
    }
}
