import SwiftUI
import AppKit

public enum NowPlayingLayout {
    public static func contentTrailingInset(showsRail: Bool) -> CGFloat {
        showsRail ? ResonantWindowTokens.upNextRailWidth + ResonantWindowTokens.upNextRailContentGap : 0
    }

    public static func coverArtSize(windowWidth: CGFloat) -> CGFloat {
        windowWidth >= 1280 ? 160 : 112
    }
}

public struct NowPlayingScreen: View {
    let tiles: [TileWallEntry]
    let lightingAnimator: LightingAnimator?
    let engine: PlaybackEngine
    let upNext: [Music]
    let spacing: ResonantSpacing
    let onBack: () -> Void
    let isEscapeActive: Bool

    @State private var upNextInteraction = UpNextInteractionState()
    @State private var draggedTime: TimeInterval?
    @FocusState private var playFocused: Bool
    @State private var playFocusVisible = false
    @Environment(\.resonantWindowSize) private var windowSize
    @Environment(\.resonantScreenSize) private var screenSize

    public init(tiles: [TileWallEntry],
                lightingAnimator: LightingAnimator?,
                engine: PlaybackEngine,
                upNext: [Music],
                spacing: ResonantSpacing,
                onBack: @escaping () -> Void,
                isEscapeActive: Bool = true) {
        self.tiles = tiles
        self.lightingAnimator = lightingAnimator
        self.engine = engine
        self.upNext = upNext
        self.spacing = spacing
        self.onBack = onBack
        self.isEscapeActive = isEscapeActive
    }

    private var showUpNext: Bool { upNextInteraction.isOpen }
    private var upNextSurface: UpNextSurface { upNextInteraction.surface(for: windowSize.width) }
    private var showsRail: Bool { upNextSurface == .rail && showUpNext }
    private var contentTrailingInset: CGFloat { NowPlayingLayout.contentTrailingInset(showsRail: showsRail) }

    private var displayedTime: TimeInterval { draggedTime ?? engine.currentTime }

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

            ResonantColors.scrimArtTop
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            ResonantColors.scrimArtBottom.ignoresSafeArea().allowsHitTesting(false)

            VStack {
                backHeader
                Spacer()
            }

            VStack {
                Spacer()
                HStack(alignment: .bottom, spacing: 18) {
                    if let track = engine.currentItem,
                       let album = albumForCurrentTrack() {
                        CoverArt(entry: album.coverEntry)
                            .frame(
                                width: NowPlayingLayout.coverArtSize(windowWidth: windowSize.width),
                                height: NowPlayingLayout.coverArtSize(windowWidth: windowSize.width)
                            )
                            .resonantArtShadow()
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
                    }
                    Spacer()
                }
                .padding(.leading, spacing.padX)
                .padding(.trailing, spacing.padX + contentTrailingInset)
                .padding(.bottom, 140)
            }

            if showsRail {
                HStack {
                    Spacer()
                    upNextEditor
                        .frame(width: ResonantWindowTokens.upNextRailWidth)
                        .frame(maxHeight: .infinity)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
                .padding(.trailing, ResonantWindowTokens.wideGutter)
                .padding(.top, ResonantWindowTokens.upNextRailTop)
                .padding(.bottom, ResonantWindowTokens.upNextRailBottom)
            }

            VStack {
                Spacer()
                scrubberRow
                    .padding(.leading, spacing.padX)
                    .padding(.trailing, spacing.padX + contentTrailingInset)
                    .padding(.bottom, 88)
            }

            VStack {
                Spacer()
                transportRow
                    .padding(.leading, spacing.padX)
                    .padding(.trailing, spacing.padX + contentTrailingInset)
                    .padding(.bottom, 28)
            }

            if upNextSurface == .overlay, showUpNext {
                Button(action: dismissUpNext) {
                    ResonantColors.scrimModal.ignoresSafeArea()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss Up Next")
                .transition(.opacity)
                HStack {
                    Spacer()
                    upNextEditor
                        .frame(width: ResonantWindowTokens.upNextDrawerWidth)
                        .frame(maxHeight: .infinity)
                        .resonantElevatedShadow()
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
                .ignoresSafeArea()
            }
        }
        .background(ResonantColors.paper)
        .animation(.easeInOut(duration: 0.36), value: showUpNext)
        .background(ResonantEscapeKeyMonitor(isActive: isEscapeActive, onEscape: handleEscape))
        .onAppear {
            PerfProbe.mark("nowplaying.appear")
            #if DEBUG
            if ProcessInfo.processInfo.environment["REBORN_ZUNE_DEBUG_UP_NEXT"] == "1", !showUpNext {
                upNextInteraction.toggle()
            }
            #endif
        }
    }

    private var backHeader: some View {
        HStack(spacing: 12) {
            ResonantIconButton(
                systemName: "chevron.left",
                label: "Back",
                size: ResonantWindowTokens.nowPlayingBackButtonSize,
                palette: .onArt,
                action: onBack
            )
            .accessibilityIdentifier("now-playing-back")
            VStack(alignment: .leading, spacing: 2) {
                ResonantText("NOW PLAYING", style: .labelS, color: ResonantColors.OnArt.v72)
                ResonantText("ESC", style: .labelS, color: ResonantColors.OnArt.v40)
            }
            Spacer()
        }
        .padding(.leading, ResonantWindowTokens.trafficLightClearX)
        .padding(.top, 40)
    }

    private var upNextEditor: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom) {
                ResonantText("up next", style: .display5, color: ResonantColors.OnArt.v100)
                Spacer()
                Button(action: engine.clearUpNext) {
                    ResonantText("Clear", style: .labelS, color: engine.upNext.isEmpty ? ResonantColors.OnArt.v40 : ResonantColors.accent)
                }
                .buttonStyle(.plain)
                .disabled(engine.upNext.isEmpty)
                .accessibilityLabel("Clear Up Next")
            }
            .padding(.top, 20)
            .padding(.horizontal, 12)
            .padding(.bottom, 12)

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
        .overlay(Rectangle().stroke(ResonantColors.OnArt.v12, lineWidth: 1))
        .accessibilityLabel("Up Next")
        .accessibilityIdentifier("up-next-editor")
    }

    private var scrubberRow: some View {
        HStack(spacing: 18) {
            ResonantText(ResonantScrubber.formatTime(displayedTime), style: .numeric, color: ResonantColors.OnArt.v55)
            ResonantScrubber(
                currentTime: engine.currentTime,
                duration: engine.duration,
                palette: .onArt,
                draggedTime: $draggedTime,
                onSeek: engine.seek
            )
            ResonantText("-\(ResonantScrubber.formatTime(max(0, engine.duration - displayedTime)))", style: .numeric, color: ResonantColors.OnArt.v55)
        }
    }

    private var transportRow: some View {
        HStack {
            HStack(spacing: 12) {
                npButton(symbol: "shuffle", label: "Shuffle", active: engine.isShuffling) { engine.isShuffling.toggle() }
                npButton(symbol: repeatSymbol, label: "Repeat", active: engine.repeatMode != .off) {
                    engine.repeatMode = engine.repeatMode.next
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 24) {
                npButton(symbol: "backward.fill", label: "Previous Track", active: false) { engine.previous() }
                playButton
                npButton(symbol: "forward.fill", label: "Next Track", active: false) { engine.next() }
            }

            HStack(spacing: 12) {
                npButton(symbol: "list.bullet", label: "Up Next", active: showUpNext, action: toggleUpNext)
                    .accessibilityIdentifier("up-next-toggle")
                volumeWidget
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var playButton: some View {
        Button { engine.togglePlayPause() } label: {
            Image(systemName: engine.state == .playing ? "pause.fill" : "play.fill")
                .font(.system(size: 16))
                .foregroundColor(ResonantColors.onAccent)
                .frame(width: 56, height: 56)
                .background(Circle().fill(ResonantColors.accent))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .resonantKeyboardActivation { engine.togglePlayPause() }
        .focusable()
        .focused($playFocused)
        .focusEffectDisabled()
        .onChange(of: playFocused) { _, newValue in
            playFocusVisible = newValue && NSApp.currentEvent?.type == .keyDown
        }
        .onKeyPress { _ in
            playFocusVisible = playFocused
            return .ignored
        }
        .simultaneousGesture(TapGesture().onEnded { playFocusVisible = false })
        .overlay {
            Circle()
                .strokeBorder(ResonantColors.focusRing, lineWidth: ResonantButtonStyle.focusRingWidth)
                .padding(-(ResonantButtonStyle.focusRingOffset + ResonantButtonStyle.focusRingWidth / 2))
                .opacity(playFocusVisible ? 1 : 0)
                .allowsHitTesting(false)
        }
        .accessibilityLabel(engine.state == .playing ? "Pause" : "Play")
        .help(engine.state == .playing ? "Pause" : "Play")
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

    private func npButton(symbol: String, label: String, active: Bool, action: @escaping () -> Void) -> some View {
        ResonantIconButton(
            systemName: symbol,
            label: label,
            palette: .onArt,
            active: active,
            action: action
        )
    }

    private func toggleUpNext() {
        upNextInteraction.toggle()
    }

    private func dismissUpNext() {
        upNextInteraction.dismissOverlay(at: windowSize.width)
    }

    private func handleEscape() {
        guard isEscapeActive else { return }
        switch upNextInteraction.handleEscape(at: windowSize.width) {
        case .dismissUpNext:
            break
        case .exitNowPlaying:
            onBack()
        }
    }

    private func albumForCurrentTrack() -> Album? {
        guard let track = engine.currentItem else { return nil }
        return MusicTileBuilderHelper.album(for: track)
    }
}

struct ResonantEscapeKeyMonitor: NSViewRepresentable {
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
