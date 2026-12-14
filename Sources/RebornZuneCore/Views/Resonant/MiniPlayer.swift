import SwiftUI
import AppKit

public enum MiniPlayerLayout {
    public static let nextPreviewMinimumWindowWidth: CGFloat = 1100
    public static let artworkSize: CGFloat = 48
    public static let playDiscSize: CGFloat = 40
    public static let restingScrubberHeight: CGFloat = 3

    public static func showsNextPreview(windowWidth: CGFloat, hasNextTrack: Bool) -> Bool {
        hasNextTrack && windowWidth >= nextPreviewMinimumWindowWidth
    }

    public static func horizontalPadding(windowWidth: CGFloat) -> CGFloat {
        if windowWidth < 1000 { return ResonantWindowTokens.compactGutter }
        if windowWidth < 1280 { return ResonantWindowTokens.regularGutter }
        return ResonantWindowTokens.wideGutter
    }
}

public struct ResonantPlayingIndicator: View {
    public init() {}

    public var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            Rectangle().frame(width: 2, height: 4)
            Rectangle().frame(width: 2, height: 8)
            Rectangle().frame(width: 2, height: 6)
        }
        .foregroundColor(ResonantColors.accent)
        .frame(width: 10, height: 8)
        .accessibilityHidden(true)
    }
}

public struct MiniPlayer: View {
    @Bindable var engine: PlaybackEngine
    let spacing: ResonantSpacing
    let onOpenNowPlaying: () -> Void
    let upNext: Music?

    @Environment(\.resonantLayout) private var layout
    @Environment(\.resonantWindowSize) private var windowSize

    public init(engine: PlaybackEngine,
                spacing: ResonantSpacing,
                upNext: Music? = nil,
                onOpenNowPlaying: @escaping () -> Void) {
        self._engine = Bindable(wrappedValue: engine)
        self.spacing = spacing
        self.upNext = upNext
        self.onOpenNowPlaying = onOpenNowPlaying
    }

    private var elastic: CGFloat { layout.windowScale }
    private var artSize: CGFloat { MiniPlayerLayout.artworkSize * elastic }
    private var metaWidth: CGFloat { 280 * elastic }
    private var metaHeight: CGFloat { MiniPlayerLayout.artworkSize * elastic }
    private var playSize: CGFloat { MiniPlayerLayout.playDiscSize * elastic }
    private var ctrlSize: CGFloat { 28 * elastic }
    private var ctrlGlyph: CGFloat { 14 * elastic }
    private var rowVPad: CGFloat { 12 * elastic }

    private var showsNextPreview: Bool {
        MiniPlayerLayout.showsNextPreview(windowWidth: windowSize.width, hasNextTrack: upNext != nil)
    }

    public var body: some View {
        HStack(spacing: 24 * elastic) {
            HStack(spacing: 16 * elastic) {
                Button(action: onOpenNowPlaying) {
                    if let current = engine.currentItem {
                        artwork(for: current)
                            .frame(width: artSize, height: artSize)
                    } else {
                        Rectangle()
                            .fill(ResonantColors.ink4)
                            .frame(width: artSize, height: artSize)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open Now Playing")

                Button(action: onOpenNowPlaying) {
                    nowView
                        .frame(maxWidth: metaWidth, minHeight: metaHeight, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if showsNextPreview, let upNext {
                nextPreview(for: upNext)
                    .accessibilityIdentifier("mini-player-next-preview")
            }

            transport
        }
        .padding(.horizontal, MiniPlayerLayout.horizontalPadding(windowWidth: windowSize.width))
        .padding(.vertical, rowVPad)
        .background(
            ResonantColors.paper
                .overlay(Rectangle()
                    .fill(ResonantColors.ink4)
                    .frame(height: 1),
                    alignment: .top)
        )
        .overlay(alignment: .top) {
            scrubber
                .frame(maxWidth: .infinity)
                .offset(y: -ResonantScrubber.hitTargetHeight / 2)
        }
    }

    private var nowView: some View {
        VStack(alignment: .leading, spacing: 4) {
            ResonantText(engine.currentItem?.title ?? "—", style: .title2)
                .lineLimit(1)
                .help(engine.currentItem?.title ?? "—")
            HStack(spacing: 8) {
                if engine.state == .playing {
                    ResonantPlayingIndicator()
                }
                ResonantText(metaLine(for: engine.currentItem), style: .labelS, color: ResonantColors.ink2)
                    .lineLimit(1)
            }
        }
    }

    private func nextPreview(for track: Music) -> some View {
        HStack(spacing: 10) {
            ResonantText("NEXT", style: .labelS, color: ResonantColors.ink3)
            artwork(for: track)
                .frame(width: 28, height: 28)
            ResonantText(track.title, style: .title3, color: ResonantColors.ink2)
                .lineLimit(1)
                .frame(maxWidth: 150, alignment: .leading)
                .help(track.title)
        }
        .frame(width: 210, alignment: .leading)
    }

    @State private var draggedTime: TimeInterval?

    private var displayedTime: TimeInterval {
        draggedTime ?? engine.currentTime
    }

    private func metaLine(for track: Music?) -> String {
        guard let track else { return "" }
        let artist = track.artist ?? track.albumArtist ?? "Unknown Artist"
        let album = track.albumTitle ?? ""
        return album.isEmpty ? artist : "\(artist) — \(album)"
    }

    private var scrubber: some View {
        ResonantScrubber(
            currentTime: engine.currentTime,
            duration: engine.duration,
            restingTrackHeight: MiniPlayerLayout.restingScrubberHeight,
            draggedTime: $draggedTime,
            onSeek: engine.seek
        )
    }

    private var transport: some View {
        HStack(spacing: 22 * elastic) {
            iconButton(symbol: "shuffle", active: engine.isShuffling) { engine.isShuffling.toggle() }
            iconButton(symbol: "backward.fill") { engine.previous() }
            playButton
            iconButton(symbol: "forward.fill") { engine.next() }
            iconButton(symbol: engine.repeatMode == .one ? "repeat.1" : "repeat", active: engine.repeatMode != .off) {
                engine.repeatMode = engine.repeatMode.next
            }
            ResonantText(
                "\(ResonantScrubber.formatTime(displayedTime)) / \(ResonantScrubber.formatTime(engine.duration))",
                style: .numeric,
                color: ResonantColors.ink3
            )
            .fixedSize()
            InlineVolumeControl(
                engine: engine,
                foregroundColor: ResonantColors.ink2,
                accentColor: ResonantColors.accent
            )
        }
        .foregroundColor(ResonantColors.ink)
    }

    private var playButton: some View {
        Button {
            engine.togglePlayPause()
        } label: {
            Image(systemName: engine.state == .playing ? "pause.fill" : "play.fill")
                .font(.system(size: 13 * elastic, weight: .medium))
                .foregroundColor(ResonantColors.onAccent)
                .frame(width: playSize, height: playSize)
                .background(Circle().fill(ResonantColors.accent))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(engine.state == .playing ? "Pause" : "Play")
    }

    private func iconButton(symbol: String, active: Bool = false, action: (() -> Void)? = nil) -> some View {
        Button {
            action?()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: ctrlGlyph, weight: .regular))
                .foregroundColor(active ? ResonantColors.accent : ResonantColors.ink)
                .frame(width: ctrlSize, height: ctrlSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func artwork(for track: Music) -> some View {
        if let data = track.artworkData, let image = decodeImage(data) {
            Image(nsImage: image).resizable().scaledToFill()
        } else {
            CoverArt(seed: track.albumTitle ?? track.title,
                     palette: ResonantSynth.palette(for: track.albumTitle ?? track.title),
                     monogram: ResonantSynth.monogram(for: track.albumTitle ?? track.title),
                     catalogTag: nil)
        }
    }

    private func decodeImage(_ data: Data) -> NSImage? { NSImage(data: data) }
}
