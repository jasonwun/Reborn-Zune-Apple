import SwiftUI
import AppKit

public struct NowPlayingScreen: View {
    let tiles: [TileWallEntry]
    let lightingAnimator: LightingAnimator?
    let engine: PlaybackEngine
    let upNext: [Music]
    let spacing: ResonantSpacing
    let onBack: () -> Void

    @State private var liked = false
    @State private var upNextInteraction = UpNextInteractionState()
    @State private var draggedTime: TimeInterval?
    @State private var backHover = false
    @Environment(\.resonantLayout) private var layout
    @Environment(\.resonantWindowSize) private var windowSize
    @Environment(\.resonantScreenSize) private var screenSize

    public init(tiles: [TileWallEntry],
                lightingAnimator: LightingAnimator?,
                engine: PlaybackEngine,
                upNext: [Music],
                spacing: ResonantSpacing,
                onBack: @escaping () -> Void) {
        self.tiles = tiles
        self.lightingAnimator = lightingAnimator
        self.engine = engine
        self.upNext = upNext
        self.spacing = spacing
        self.onBack = onBack
    }

    private var showUpNext: Bool { upNextInteraction.isOpen }
    private func toggleUpNext() { upNextInteraction.toggle() }
    private func dismissUpNext() { upNextInteraction.dismissOverlay(at: windowSize.width) }

    private var displayedTime: TimeInterval { draggedTime ?? engine.currentTime }
    private var displayedProgress: CGFloat {
        guard engine.duration > 0 else { return 0 }
        return CGFloat(min(max(displayedTime / engine.duration, 0), 1))
    }

    public var body: some View {
        ZStack {
            ScreenAnchorContainer(
                wallSize: TileWallView.frozenPanelSize(
                    entry: windowSize,
                    screen: screenSize,
                    unitSize: 50
                ),
                screenSize: screenSize
            ) {
                if ProcessInfo.processInfo.environment["REBORN_ZUNE_DEBUG_VIEW_WALL"] == "1" {
                    TileWallView(tiles: tiles, lightingAnimator: lightingAnimator)
                } else {
                    CanvasTileWallView(tiles: tiles, lightingAnimator: lightingAnimator)
                }
            }
            .ignoresSafeArea()

            ResonantColors.scrimArtTop.ignoresSafeArea().allowsHitTesting(false)
            ResonantColors.scrimArtBottom.ignoresSafeArea().allowsHitTesting(false)

            VStack {
                HStack {
                    bigBackButton.offset(x: -backButtonCrop, y: -backButtonCrop)
                    Spacer()
                }
                Spacer()
            }

            VStack {
                Spacer()
                HStack(alignment: .bottom, spacing: 18) {
                    if let track = engine.currentItem,
                       let album = albumForCurrentTrack() {
                        CoverArt(entry: album.coverEntry)
                            .frame(width: 120, height: 120)
                        VStack(alignment: .leading, spacing: 6) {
                            ResonantText(track.title, style: .display3, color: ResonantColors.OnArt.v100)
                                .lineLimit(2)
                                .frame(maxWidth: 520, alignment: .leading)
                                .fixedSize(horizontal: true, vertical: false)
                                .help(track.title)
                            ResonantText(track.albumArtist ?? track.artist ?? "Unknown Artist", style: .title1, color: ResonantColors.OnArt.v72)
                                .lineLimit(1)
                            ResonantText(ResonantSynth.runtime(seconds: track.duration), style: .numeric, color: ResonantColors.OnArt.v55)
                        }
                        .padding(.bottom, 6)
                        likeButton
                    }
                    Spacer()
                }
                .padding(.leading, spacing.padX)
                .padding(.bottom, 140)
            }

            if windowSize.width >= 1000 {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        upNextEditor
                            .frame(width: 300, height: 420)
                            .padding(.trailing, spacing.padX)
                            .padding(.bottom, 140)
                            .opacity(showUpNext ? 1 : 0)
                            .offset(x: showUpNext ? 0 : 24)
                            .allowsHitTesting(showUpNext)
                    }
                }
            }

            VStack {
                Spacer()
                scrubberRow
                    .padding(.horizontal, spacing.padX)
                    .padding(.bottom, 88)
            }

            VStack {
                Spacer()
                transportRow
                    .padding(.horizontal, spacing.padX)
                    .padding(.bottom, 28)
            }

            if windowSize.width < 1000, showUpNext {
                Button(action: dismissUpNext) {
                    ResonantColors.scrimModal.ignoresSafeArea()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss Up Next")
                .transition(.opacity)
                HStack {
                    Spacer()
                    upNextEditor
                        .frame(width: 340)
                        .frame(maxHeight: .infinity)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
                .ignoresSafeArea()
            }
        }
        .background(ResonantColors.paper)
        .animation(.easeInOut(duration: 0.3), value: showUpNext)
        .background(EscapeKeyMonitor(isActive: true) {
            if windowSize.width < 1000 && showUpNext {
                dismissUpNext()
            } else {
                onBack()
            }
        })
        .onAppear { PerfProbe.mark("nowplaying.appear") }
    }

    private var backButtonCrop: CGFloat {
        let s = layout.windowScale
        return 42 * (s >= 1 ? s : max(0, (s - 0.8) / 0.2))
    }

    private var bigBackButton: some View {
        let s = layout.windowScale
        return Button(action: onBack) {
            Image(systemName: "chevron.left")
                .font(.system(size: 88 * s, weight: .light))
                .foregroundColor(backHover ? ResonantColors.accent : ResonantColors.OnArt.v100)
        }
        .frame(width: 168 * s, height: 168 * s)
        .background(Circle().fill(ResonantColors.OnArt.v05))
        .overlay(Circle().strokeBorder(
            backHover ? ResonantColors.accent : ResonantColors.OnArt.v100,
            lineWidth: 11 * s
        ))
        .clipShape(Circle())
        .buttonStyle(.plain)
        .onHover { backHover = $0 }
    }

    private var likeButton: some View {
        Button { liked.toggle() } label: {
            Image(systemName: liked ? "heart.fill" : "heart")
                .font(.system(size: 22))
                .foregroundColor(liked ? ResonantColors.accent : ResonantColors.OnArt.v72)
        }
        .padding(.bottom, 4)
        .buttonStyle(.plain)
    }

    private var upNextEditor: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                ResonantText("UP NEXT", style: .labelS, color: ResonantColors.OnArt.v100)
                Spacer()
                Button(action: engine.clearUpNext) {
                    ResonantText("Clear", style: .labelS, color: engine.upNext.isEmpty ? ResonantColors.OnArt.v40 : ResonantColors.accent)
                }
                    .buttonStyle(.plain)
                    .disabled(engine.upNext.isEmpty)
                    .accessibilityLabel("Clear Up Next")
            }
            .padding(16)

            if engine.upNext.isEmpty {
                ResonantText("No upcoming tracks", style: .body, color: ResonantColors.OnArt.v55)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(16)
            } else {
                List {
                    ForEach(Array(engine.upNext.enumerated()), id: \.offset) { index, track in
                        ResonantTrackRow(
                            variant: .upNext,
                            palette: .onArt,
                            number: index + 1,
                            track: track,
                            playing: engine.currentItem?.id == track.id,
                            onRemove: { engine.removeUpNext(at: index) }
                        )
                        .listRowInsets(EdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    }
                    .onMove { source, destination in
                        engine.moveUpNext(fromOffsets: source, toOffset: destination)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(Color.clear)
            }
        }
        .foregroundColor(ResonantColors.OnArt.v100)
        .background(ResonantColors.scrimPanel)
        .overlay(Rectangle().stroke(ResonantColors.OnArt.v12, lineWidth: 0.5))
        .accessibilityLabel("Up Next")
        .accessibilityIdentifier("up-next-editor")
    }

    private var scrubberRow: some View {
        HStack(spacing: 18) {
            ResonantText(format(displayedTime), style: .numeric, color: ResonantColors.OnArt.v55)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(ResonantColors.OnArt.v24)
                        .frame(height: 2)
                    let prog = displayedProgress
                    Rectangle()
                        .fill(ResonantColors.accent)
                        .frame(width: geo.size.width * prog, height: 2)
                    Circle()
                        .fill(ResonantColors.accent)
                        .frame(width: 10, height: 10)
                        .offset(x: geo.size.width * prog - 5)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            draggedTime = time(at: value.location.x, width: geo.size.width)
                        }
                        .onEnded { value in
                            let time = time(at: value.location.x, width: geo.size.width)
                            draggedTime = nil
                            engine.seek(to: time)
                        }
                )
            }
            .frame(height: 20)
            ResonantText("-\(format(max(0, engine.duration - displayedTime)))", style: .numeric, color: ResonantColors.OnArt.v55)
        }
    }

    private var transportRow: some View {
        HStack {
            HStack(spacing: 22) {
                npButton(symbol: "shuffle", active: engine.isShuffling) { engine.isShuffling.toggle() }
                npButton(symbol: repeatSymbol, active: engine.repeatMode != .off) {
                    engine.repeatMode = engine.repeatMode.next
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 26) {
                npButton(symbol: "backward.fill", active: false) { engine.previous() }
                Button { engine.togglePlayPause() } label: {
                    Image(systemName: engine.state == .playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 16))
                        .foregroundColor(ResonantColors.onAccent)
                        .frame(width: 52, height: 52)
                        .background(Circle().fill(ResonantColors.accent))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(engine.state == .playing ? "Pause" : "Play")
                npButton(symbol: "forward.fill", active: false) { engine.next() }
            }

            HStack(spacing: 22) {
                npButton(symbol: "list.bullet", active: showUpNext, action: toggleUpNext)
                    .accessibilityLabel("Up Next")
                    .accessibilityIdentifier("up-next-toggle")
                volumeWidget
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var volumeWidget: some View {
        InlineVolumeControl(
            engine: engine,
            foregroundColor: ResonantColors.OnArt.v72,
            accentColor: ResonantColors.accent
        )
    }

    private var repeatSymbol: String {
        switch engine.repeatMode {
        case .one: "repeat.1"
        default: "repeat"
        }
    }

    private func npButton(symbol: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18))
                .foregroundColor(active ? ResonantColors.accent : ResonantColors.OnArt.v72)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func time(at x: CGFloat, width: CGFloat) -> TimeInterval {
        guard width > 0, engine.duration > 0 else { return 0 }
        return TimeInterval(min(max(x / width, 0), 1)) * engine.duration
    }

    private func format(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private func albumForCurrentTrack() -> Album? {
        guard let track = engine.currentItem else { return nil }
        return MusicTileBuilderHelper.album(for: track)
    }
}

private struct EscapeKeyMonitor: NSViewRepresentable {
    let isActive: Bool
    let onEscape: () -> Void

    final class Coordinator { var monitor: Any? }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        updateMonitor(context: context)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) { updateMonitor(context: context) }

    private func updateMonitor(context: Context) {
        if !isActive, let monitor = context.coordinator.monitor {
            NSEvent.removeMonitor(monitor)
            context.coordinator.monitor = nil
        } else if isActive, context.coordinator.monitor == nil {
            context.coordinator.monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                guard event.keyCode == 53 else { return event }
                Task { @MainActor in onEscape() }
                return nil
            }
        }
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        if let monitor = coordinator.monitor { NSEvent.removeMonitor(monitor) }
    }
}

enum MusicTileBuilderHelper {
    static func album(for track: Music) -> Album? {
        Album(
            id: Album.makeID(title: track.albumTitle ?? track.title,
                             albumArtist: track.albumArtist ?? track.artist ?? "Unknown Artist"),
            title: track.albumTitle ?? track.title,
            albumArtist: track.albumArtist ?? track.artist ?? "Unknown Artist",
            year: track.year,
            tracks: [track]
        )
    }
}
