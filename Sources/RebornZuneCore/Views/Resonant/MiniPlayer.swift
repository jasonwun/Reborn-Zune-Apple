import SwiftUI
import AppKit

public enum MiniPlayerLayout {
    public static let nextPreviewMinimumWindowWidth: CGFloat = 1100

    public static func showsNextPreview(windowWidth: CGFloat, hasNextTrack: Bool) -> Bool {
        hasNextTrack && windowWidth >= nextPreviewMinimumWindowWidth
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
    private var artBox: CGFloat { 44 * elastic }
    private var artFrame: CGFloat { 44 * elastic }
    private var metaWidth: CGFloat { 280 * elastic }
    private var metaHeight: CGFloat { 44 * elastic }
    private var playSize: CGFloat { 38 * elastic }
    private var ctrlSize: CGFloat { 28 * elastic }
    private var ctrlGlyph: CGFloat { 14 * elastic }
    private var rowVPad: CGFloat { 12 * elastic }

    private var showsNextPreview: Bool {
        MiniPlayerLayout.showsNextPreview(windowWidth: windowSize.width, hasNextTrack: upNext != nil)
    }

    public var body: some View {
        HStack(spacing: 24 * elastic) {
            Button(action: onOpenNowPlaying) {
                if let current = engine.currentItem {
                    artwork(for: current)
                        .frame(width: artFrame, height: artFrame)
                } else {
                    Rectangle()
                        .fill(ResonantColors.ink4)
                        .frame(width: artFrame, height: artFrame)
                }
            }
            .buttonStyle(.plain)
            .frame(width: artBox, alignment: .leading)
            .accessibilityLabel("Open Now Playing")

            Button(action: onOpenNowPlaying) {
                nowView
                    .frame(width: metaWidth, height: metaHeight, alignment: .leading)
            }
            .buttonStyle(.plain)

            scrubber
                .frame(maxWidth: .infinity)

            if showsNextPreview, let upNext {
                nextPreview(for: upNext)
                    .accessibilityIdentifier("mini-player-next-preview")
            }

            transport
        }
        .padding(.horizontal, spacing.padX)
        .padding(.vertical, rowVPad)
        .background(
            ResonantColors.paper
                .overlay(Rectangle()
                    .fill(ResonantColors.ink4)
                    .frame(height: 0.5),
                    alignment: .top)
        )
    }

    private var nowView: some View {
        VStack(alignment: .leading, spacing: 4) {
            ResonantText(engine.currentItem?.title ?? "—", style: .title1)
                .lineLimit(1)
                .help(engine.currentItem?.title ?? "—")
            HStack(spacing: 8) {
                if engine.state == .playing {
                    Circle()
                        .fill(ResonantColors.accent)
                        .frame(width: 8, height: 8)
                        .opacity(pulseOpacity)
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

    @State private var pulseOpacity: Double = 1.0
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
        HStack(spacing: 10) {
            ResonantText(ResonantScrubber.formatTime(displayedTime), style: .numeric, color: ResonantColors.ink3)
            ResonantScrubber(
                currentTime: engine.currentTime,
                duration: engine.duration,
                draggedTime: $draggedTime,
                onSeek: engine.seek
            )
            ResonantText("-\(ResonantScrubber.formatTime(max(0, engine.duration - displayedTime)))", style: .numeric, color: ResonantColors.ink3)
        }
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
