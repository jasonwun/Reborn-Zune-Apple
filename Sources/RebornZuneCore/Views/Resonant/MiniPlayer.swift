import SwiftUI
import AppKit

@MainActor private struct ResonantScrubberTabActionKey: @preconcurrency EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

extension EnvironmentValues {
    var resonantScrubberTabAction: (() -> Void)? {
        get { self[ResonantScrubberTabActionKey.self] }
        set { self[ResonantScrubberTabActionKey.self] = newValue }
    }
}

enum MiniPlayerTabPolicy {
    static func action(
        for route: ResonantRouter.Route,
        requestFocus: @escaping () -> Void
    ) -> (() -> Void)? {
        guard case .playlist = route else { return nil }
        return requestFocus
    }
}

public enum MiniPlayerLayout {
    public static let height: CGFloat = 72
    public static let nextPreviewMinimumWindowWidth: CGFloat = 1100
    public static let artworkSize: CGFloat = 48
    public static let playDiscSize: CGFloat = 36
    public static let restingScrubberHeight: CGFloat = 3
    public static let activeScrubberHeight: CGFloat = 5
    public static let scrubberThumbDiameter: CGFloat = 10
    public static let scrubberHitTargetHeight: CGFloat = 28
    public static let timeFontSize: CGFloat = 13
    public static let minimumTimeColumnWidth: CGFloat = 34
    public static let timeSpacing: CGFloat = 12
    public static let transportCenterY: CGFloat = 46
    public static let transportFrame = CGRect(
        x: 0, y: transportCenterY - playDiscSize / 2,
        width: 4 * 28 + playDiscSize + 4 * transportSpacing, height: playDiscSize)
    public static let columnSpacing: CGFloat = 24
    public static let transportSpacing: CGFloat = 8
    public static let artistSubtitleSize: CGFloat = 16
    public static let artistSubtitleLineHeight: CGFloat = 20

    public static func artistSubtitle(for track: Music) -> String {
        track.artist ?? track.albumArtist ?? "Unknown Artist"
    }

    public static func transportWidth(scale: CGFloat) -> CGFloat {
        (4 * 28 + playDiscSize + 4 * transportSpacing) * scale
    }

    public static func sideColumnWidth(windowWidth: CGFloat, duration: TimeInterval, scale: CGFloat) -> CGFloat {
        max(0, (windowWidth - 2 * horizontalPadding(windowWidth: windowWidth)
            - centerColumnWidth(windowWidth: windowWidth, duration: duration) - 2 * columnSpacing) / 2)
    }

    public static func timeColumnWidth(duration: TimeInterval) -> CGFloat {
        max(minimumTimeColumnWidth, CGFloat(ResonantScrubber.formatTime(duration).count) * 8)
    }

    public static func trackWidth(windowWidth: CGFloat) -> CGFloat {
        windowWidth >= nextPreviewMinimumWindowWidth ? 324 : 196
    }

    public static func centerColumnWidth(windowWidth: CGFloat, duration: TimeInterval) -> CGFloat {
        trackWidth(windowWidth: windowWidth) + 2 * timeSpacing + 2 * timeColumnWidth(duration: duration)
    }

    public static func centerColumnFrame(windowWidth: CGFloat, duration: TimeInterval) -> CGRect {
        let width = centerColumnWidth(windowWidth: windowWidth, duration: duration)
        return CGRect(
            x: (windowWidth - width) / 2, y: 0,
            width: width, height: scrubberHitTargetHeight + playDiscSize)
    }

    public static func showsNextPreview(windowWidth: CGFloat, duration: TimeInterval, hasNextTrack: Bool) -> Bool {
        let requiredWidth = artworkSize + 150 + 210 + 2 * 12
        return hasNextTrack && windowWidth >= nextPreviewMinimumWindowWidth &&
            sideColumnWidth(windowWidth: windowWidth, duration: duration, scale: 1) >= requiredWidth
    }

    public static func horizontalPadding(windowWidth: CGFloat) -> CGFloat {
        if windowWidth < 1000 { return ResonantWindowTokens.compactGutter }
        if windowWidth < 1280 { return ResonantWindowTokens.regularGutter }
        return ResonantWindowTokens.wideGutter
    }
}

struct MiniPlayerArtistText: View {
    let text: String
    let scale: CGFloat

    static func font(for text: String, scale: CGFloat) -> NSFont {
        ResonantFontRegistrar.ensureRegistered()
        let size = MiniPlayerLayout.artistSubtitleSize * scale
        guard !ResonantTextStyle.title3.containsCJK(text) else {
            return NSFont.systemFont(ofSize: size, weight: .regular)
        }
        return NSFont(name: "BarlowCondensed-Regular", size: size)
            ?? NSFont.systemFont(ofSize: size, weight: .regular)
    }

    var body: some View {
        Text(text)
            .font(Font(Self.font(for: text, scale: scale)))
            .foregroundColor(ResonantColors.ink2)
            .lineSpacing((MiniPlayerLayout.artistSubtitleLineHeight - MiniPlayerLayout.artistSubtitleSize) * scale)
            .lineLimit(1)
            .help(text)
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
    let onOpenUpNext: () -> Void
    let scrubberGeometry: MiniPlayerScrubberGeometry
    let upNext: Music?

    @Environment(\.resonantWindowSize) private var windowSize
    @Environment(\.resonantScrubberTabAction) private var scrubberTabAction

    public init(engine: PlaybackEngine,
                spacing: ResonantSpacing,
                upNext: Music? = nil,
                onOpenNowPlaying: @escaping () -> Void,
                onOpenUpNext: @escaping () -> Void = {},
                scrubberGeometry: MiniPlayerScrubberGeometry = MiniPlayerScrubberGeometry()) {
        self._engine = Bindable(wrappedValue: engine)
        self.spacing = spacing
        self.upNext = upNext
        self.onOpenNowPlaying = onOpenNowPlaying
        self.onOpenUpNext = onOpenUpNext
        self.scrubberGeometry = scrubberGeometry
    }

    private var artSize: CGFloat { MiniPlayerLayout.artworkSize }
    private var metaWidth: CGFloat { showsNextPreview ? 150 : 280 }
    private var centerWidth: CGFloat {
        MiniPlayerLayout.centerColumnWidth(windowWidth: windowSize.width, duration: engine.duration)
    }
    private var timeWidth: CGFloat { MiniPlayerLayout.timeColumnWidth(duration: engine.duration) }
    private var sideColumnWidth: CGFloat {
        MiniPlayerLayout.sideColumnWidth(windowWidth: windowSize.width, duration: engine.duration, scale: 1)
    }
    private var metaHeight: CGFloat { MiniPlayerLayout.artworkSize }
    private var playSize: CGFloat { MiniPlayerLayout.playDiscSize }
    private var ctrlSize: CGFloat { 28 }
    private var ctrlGlyph: CGFloat { 14 }

    private var showsNextPreview: Bool {
        MiniPlayerLayout.showsNextPreview(
            windowWidth: windowSize.width, duration: engine.duration, hasNextTrack: upNext != nil)
    }

    public var body: some View {
        HStack(alignment: .top, spacing: MiniPlayerLayout.columnSpacing) {
            HStack(spacing: 12) {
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

                nowView
                    .frame(maxWidth: metaWidth, minHeight: metaHeight, alignment: .leading)

                if showsNextPreview, let upNext {
                    nextPreview(for: upNext)
                        .accessibilityIdentifier("mini-player-next-preview")
                }
            }
            .frame(width: sideColumnWidth, height: MiniPlayerLayout.height, alignment: .leading)

            VStack(spacing: 0) {
                HStack(spacing: MiniPlayerLayout.timeSpacing) {
                    MiniPlayerTimeText(displayedTime)
                        .frame(width: timeWidth, alignment: .trailing)
                        .accessibilityIdentifier("mini-player-elapsed-time")
                    scrubber
                        .frame(width: MiniPlayerLayout.trackWidth(windowWidth: windowSize.width))
                        .background(MiniPlayerScrubberFrameReporter(geometry: scrubberGeometry))
                    MiniPlayerTimeText(engine.duration)
                        .foregroundColor(ResonantColors.ink2)
                        .frame(width: timeWidth, alignment: .leading)
                        .accessibilityIdentifier("mini-player-duration")
                }
                .frame(height: MiniPlayerLayout.scrubberHitTargetHeight)
                transport
                    .frame(width: MiniPlayerLayout.transportWidth(scale: 1), height: playSize)
                    .accessibilityIdentifier("mini-player-transport")
            }
            .frame(width: centerWidth, height: MiniPlayerLayout.scrubberHitTargetHeight + playSize, alignment: .top)

            trailingControls
                .frame(width: sideColumnWidth, height: MiniPlayerLayout.height, alignment: .trailing)
        }
        .padding(.horizontal, MiniPlayerLayout.horizontalPadding(windowWidth: windowSize.width))
        .frame(height: MiniPlayerLayout.height, alignment: .top)
        .background(
            ResonantColors.paper
                .overlay(Rectangle()
                    .fill(ResonantColors.ink4)
                    .frame(height: 1),
                    alignment: .top)
        )
        .background(MiniPlayerKeyMonitor(
            isScrubberFocused: scrubberFocused,
            isSeekingEnabled: ResonantScrubber.isSeekingEnabled(duration: engine.duration),
            action: scrubberTabAction,
            onArrow: { delta in
                scrubberKeyboardRequest.id += 1
                scrubberKeyboardRequest.delta = delta
            }
        ))
    }

    private struct MiniPlayerTimeText: View {
        let time: TimeInterval

        init(_ time: TimeInterval) {
            self.time = time
        }

        var body: some View {
            Text(ResonantScrubber.formatTime(time))
                .font(ResonantFont.mono(MiniPlayerLayout.timeFontSize, weight: .regular))
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
        }
    }

    private var nowView: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button(action: onOpenNowPlaying) {
                ResonantText(engine.currentItem?.title ?? "—", style: .title2)
                    .lineLimit(1)
                    .help(engine.currentItem?.title ?? "—")
            }
            .buttonStyle(.plain)
            HStack(spacing: 8) {
                if engine.state == .playing {
                    ResonantPlayingIndicator()
                }
                MiniPlayerArtistText(text: metaLine(for: engine.currentItem), scale: 1)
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
    @State private var scrubberKeyboardRequest = ResonantScrubberKeyboardRequest()
    @FocusState private var scrubberFocused: Bool

    private var displayedTime: TimeInterval {
        draggedTime ?? engine.currentTime
    }

    private func metaLine(for track: Music?) -> String {
        guard let track else { return "" }
        return MiniPlayerLayout.artistSubtitle(for: track)
    }

    private var scrubber: some View {
        ResonantScrubber(
            currentTime: engine.currentTime,
            duration: engine.duration,
            restingTrackHeight: MiniPlayerLayout.restingScrubberHeight,
            activeTrackHeight: MiniPlayerLayout.activeScrubberHeight,
            thumbDiameter: MiniPlayerLayout.scrubberThumbDiameter,
            hitTargetHeight: MiniPlayerLayout.scrubberHitTargetHeight,
            thumbColor: ResonantColors.ink,
            draggedTime: $draggedTime,
            currentItemID: engine.currentItem?.id,
            keyboardRequest: $scrubberKeyboardRequest,
            focused: $scrubberFocused,
            onSeek: { time, itemID in
                ResonantSeekPolicy.seek(to: time, itemID: itemID, engine: engine)
            }
        )
    }

    private var transport: some View {
        HStack(spacing: MiniPlayerLayout.transportSpacing) {
            iconButton(symbol: "shuffle", active: engine.isShuffling) { engine.isShuffling.toggle() }
            iconButton(symbol: "backward.fill") { engine.previous() }
            playButton
            iconButton(symbol: "forward.fill") { engine.next() }
            iconButton(symbol: engine.repeatMode == .one ? "repeat.1" : "repeat", active: engine.repeatMode != .off) {
                engine.repeatMode = engine.repeatMode.next
            }
        }
        .foregroundColor(ResonantColors.ink)
        .disabled(engine.currentItem == nil)
    }

    private var trailingControls: some View {
        HStack(spacing: 12) {
            InlineVolumeControl(
                engine: engine,
                foregroundColor: ResonantColors.ink2,
                accentColor: ResonantColors.accent
            )
            ResonantIconButton(
                systemName: "list.bullet",
                label: "Up Next",
                size: 28,
                action: onOpenUpNext
            )
            .accessibilityIdentifier("mini-player-up-next-open")
        }
    }

    private var playButton: some View {
        Button {
            engine.togglePlayPause()
        } label: {
            Image(systemName: engine.state == .playing ? "pause.fill" : "play.fill")
                .font(.system(size: 13, weight: .medium))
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

struct MiniPlayerKeyMonitor: NSViewRepresentable {
    let isScrubberFocused: Bool
    let isSeekingEnabled: Bool
    let action: (() -> Void)?
    let onArrow: (TimeInterval) -> Void

    final class Coordinator {
        var monitor: Any?
        weak var view: NSView?
        var isScrubberFocused = false
        var isSeekingEnabled = false
        var action: (() -> Void)?
        var onArrow: ((TimeInterval) -> Void)?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.view = view
        context.coordinator.isScrubberFocused = isScrubberFocused
        context.coordinator.isSeekingEnabled = isSeekingEnabled
        context.coordinator.action = action
        context.coordinator.onArrow = onArrow
        installMonitor(context.coordinator)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.view = view
        context.coordinator.isScrubberFocused = isScrubberFocused
        context.coordinator.isSeekingEnabled = isSeekingEnabled
        context.coordinator.action = action
        context.coordinator.onArrow = onArrow
    }

    private func installMonitor(_ coordinator: Coordinator) {
        guard coordinator.monitor == nil else { return }
        coordinator.monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard coordinator.isScrubberFocused,
                  let window = coordinator.view?.window, event.window == window,
                  event.modifierFlags.intersection([.command, .option, .control, .shift]) == [] else {
                return event
            }
            if event.keyCode == 48, let action = coordinator.action {
                MainActor.assumeIsolated { action() }
                return nil
            }
            if coordinator.isSeekingEnabled, let onArrow = coordinator.onArrow {
                let delta: TimeInterval
                switch event.keyCode {
                case 123: delta = -5
                case 124: delta = 5
                default: return event
                }
                MainActor.assumeIsolated { onArrow(delta) }
                return nil
            }
            return event
        }
    }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        if let monitor = coordinator.monitor { NSEvent.removeMonitor(monitor) }
        coordinator.monitor = nil
    }
}

@MainActor
public final class MiniPlayerScrubberGeometry {
    private weak var scrubberView: NSView?

    public init() {}

    var frame: CGRect {
        guard let scrubberView, let window = scrubberView.window,
              let contentView = window.contentView, !scrubberView.bounds.isEmpty else { return .null }
        let frame = scrubberView.convert(scrubberView.bounds, to: nil)
        return CGRect(
            x: frame.minX, y: contentView.bounds.height - frame.maxY,
            width: frame.width, height: frame.height)
    }

    func attach(to view: NSView) {
        scrubberView = view
    }

    func detach(_ view: NSView) {
        if scrubberView === view { scrubberView = nil }
    }
}

struct MiniPlayerScrubberFrameReporter: NSViewRepresentable {
    let geometry: MiniPlayerScrubberGeometry

    final class Coordinator {
        let geometry: MiniPlayerScrubberGeometry

        init(geometry: MiniPlayerScrubberGeometry) {
            self.geometry = geometry
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(geometry: geometry) }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.geometry.attach(to: view)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.geometry.attach(to: view)
    }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        coordinator.geometry.detach(view)
    }
}
