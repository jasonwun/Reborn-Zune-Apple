import SwiftUI
import AppKit
import UniformTypeIdentifiers

public enum NowPlayingLayout {
    public static let backHeaderTopInset: CGFloat = 10
    public static let backButtonBorderWidth: CGFloat = 1
    public static let escapeKeycapBorderWidth: CGFloat = 1

    public static func sourceEyebrow(albumTitle: String?, year: Int?) -> String? {
        guard let albumTitle else { return nil }
        let album = albumTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !album.isEmpty else { return nil }
        return year.map { "FROM \(album) · \($0)" } ?? "FROM \(album)"
    }

    public static func contentTrailingInset(showsRail: Bool) -> CGFloat {
        showsRail ? ResonantWindowTokens.upNextRailWidth + ResonantWindowTokens.upNextRailContentGap : 0
    }

    public static func contentWidth(windowWidth: CGFloat, showsRail: Bool) -> CGFloat {
        max(0, windowWidth - 2 * ResonantWindowTokens.gutter(windowWidth: windowWidth)
            - contentTrailingInset(showsRail: showsRail))
    }

    public static func contentTrailingEdge(windowWidth: CGFloat, showsRail: Bool) -> CGFloat {
        ResonantWindowTokens.gutter(windowWidth: windowWidth)
            + contentWidth(windowWidth: windowWidth, showsRail: showsRail)
    }

    public static func dropDestination(source: Int, destination: Int) -> Int {
        destination > source ? destination + 1 : destination
    }

    public static func drawerFrame(windowSize: CGSize) -> CGRect {
        let width = ResonantWindowTokens.upNextDrawerWidth
        return CGRect(
            x: windowSize.width - width,
            y: 0,
            width: width,
            height: windowSize.height
        )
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
    let onSaveUpNext: () -> Void
    let isEscapeActive: Bool

    @Binding var upNextInteraction: UpNextInteractionState
    @State private var draggedTime: TimeInterval?
    @FocusState private var playFocused: Bool
    @State private var playFocusVisible = false
    @State private var upNextKeyboardNavigation = false
    @State private var selectedUpNextTrackID: String?
    @Environment(\.resonantWindowSize) private var windowSize
    @Environment(\.resonantScreenSize) private var screenSize

    public init(tiles: [TileWallEntry],
                lightingAnimator: LightingAnimator?,
                engine: PlaybackEngine,
                upNext: [Music],
                spacing: ResonantSpacing,
                upNextInteraction: Binding<UpNextInteractionState>,
                onBack: @escaping () -> Void,
                onSaveUpNext: @escaping () -> Void = {},
                isEscapeActive: Bool = true) {
        self.tiles = tiles
        self.lightingAnimator = lightingAnimator
        self.engine = engine
        self.upNext = upNext
        self.spacing = spacing
        self._upNextInteraction = upNextInteraction
        self.onBack = onBack
        self.onSaveUpNext = onSaveUpNext
        self.isEscapeActive = isEscapeActive
    }

    private var showUpNext: Bool { upNextInteraction.isOpen }
    private var upNextSurface: UpNextSurface { upNextInteraction.surface(for: windowSize.width) }
    private var showsRail: Bool { upNextSurface == .rail && showUpNext }
    private var contentWidth: CGFloat {
        NowPlayingLayout.contentWidth(windowWidth: windowSize.width, showsRail: showsRail)
    }
    private var gutter: CGFloat { ResonantWindowTokens.gutter(windowWidth: windowSize.width) }

    private var displayedTime: TimeInterval { draggedTime ?? engine.currentTime }
    private var drawerFrame: CGRect { NowPlayingLayout.drawerFrame(windowSize: windowSize) }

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
                            if let source = NowPlayingLayout.sourceEyebrow(
                                albumTitle: track.albumTitle,
                                year: track.year
                            ) {
                                ResonantText(source, style: .labelS, color: ResonantColors.OnArt.v55)
                                    .lineLimit(1)
                            }
                            ResonantText(track.title, style: .display3, color: ResonantColors.OnArt.v100)
                                .lineLimit(2)
                                .frame(maxWidth: 520, alignment: .leading)
                                .fixedSize(horizontal: true, vertical: false)
                                .help(track.title)
                            ResonantText(track.albumArtist ?? track.artist ?? "Unknown Artist", style: .title1, color: ResonantColors.OnArt.v72)
                                .lineLimit(1)
                        }
                        .padding(.bottom, 6)
                    }
                    Spacer()
                }
                .frame(width: contentWidth)
                .padding(.leading, gutter)
                .padding(.bottom, 140)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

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
                    .frame(width: contentWidth)
                    .padding(.leading, gutter)
                    .padding(.bottom, 88)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack {
                Spacer()
                transportRow
                    .frame(width: contentWidth)
                    .padding(.leading, gutter)
                    .padding(.bottom, 28)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(ResonantColors.paper)
        .overlay {
            if upNextSurface == .overlay, showUpNext {
                ZStack(alignment: .trailing) {
                    Button(action: dismissUpNext) {
                        ResonantColors.scrimModal.ignoresSafeArea()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dismiss Up Next")
                    .transition(.opacity)
                    upNextEditor
                        .frame(width: drawerFrame.width, height: drawerFrame.height)
                        .resonantElevatedShadow()
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                        .position(x: drawerFrame.midX, y: drawerFrame.midY)
                }
                .ignoresSafeArea()
            }
        }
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
            .overlay {
                Rectangle().strokeBorder(
                    ResonantColors.OnArt.v24,
                    lineWidth: NowPlayingLayout.backButtonBorderWidth
                )
            }
            .accessibilityIdentifier("now-playing-back")
            HStack(spacing: 8) {
                ResonantText("NOW PLAYING", style: .labelS, color: ResonantColors.OnArt.v72)
                ResonantKeycap("ESC", onArt: true, borderWidth: NowPlayingLayout.escapeKeycapBorderWidth)
                    .accessibilityIdentifier("now-playing-escape-keycap")
            }
            Spacer()
        }
        .padding(.leading, ResonantWindowTokens.trafficLightClearX)
        .padding(.top, NowPlayingLayout.backHeaderTopInset)
    }

    private var upNextEditor: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom) {
                ResonantText("up next", style: .display5, color: ResonantColors.OnArt.v100)
                Spacer()
                ResonantText(
                    UpNextPresentation.headerMeta(durations: engine.upNext.map(\.duration)),
                    style: .labelS,
                    color: ResonantColors.OnArt.v72
                )
                .fixedSize()
                .accessibilityIdentifier("up-next-meta")
            }
            .padding(.top, 20)
            .padding(.horizontal, 12)
            .padding(.bottom, 12)

            HStack(spacing: 8) {
                ResonantButton("Clear", variant: .ghost, size: .s, action: engine.clearUpNext)
                    .disabled(engine.upNext.isEmpty)
                    .accessibilityLabel("Clear Up Next")
                ResonantButton("Save as playlist", variant: .ghost, size: .s, action: onSaveUpNext)
                    .disabled(engine.upNext.isEmpty)
                    .accessibilityIdentifier("save-up-next-as-playlist")
                Spacer(minLength: 0)
                if upNextSurface == .overlay {
                    ResonantIconButton(
                        systemName: "xmark",
                        label: "Close Up Next",
                        size: 28,
                        palette: .onArt,
                        action: dismissUpNext
                    )
                    .accessibilityIdentifier("close-up-next-drawer")
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
            .overlay(alignment: .bottom) {
                Rectangle().fill(ResonantColors.OnArt.v12).frame(height: 1)
            }

            if engine.upNext.isEmpty {
                ResonantText("No upcoming tracks", style: .body, color: ResonantColors.OnArt.v55)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(16)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(engine.upNext.enumerated()), id: \.offset) { index, track in
                            ResonantTrackRow(
                                variant: .upNext,
                                palette: .onArt,
                                number: index + 1,
                                track: track,
                                playing: engine.currentItem?.id == track.id,
                                selected: selectedUpNextTrackID == track.id,
                                onSelect: { selectedUpNextTrackID = track.id },
                                onRemove: { engine.removeUpNext(at: index) },
                                revealsActions: upNextKeyboardNavigation
                            )
                            .padding(.horizontal, 12)
                            .onDrag { NSItemProvider(object: String(index) as NSString) }
                            .onDrop(of: [UTType.plainText.identifier], isTargeted: nil) { providers in
                                dropUpNext(providers, at: index)
                            }
                        }
                    }
                    .focusSection()
                }
                .background(Color.clear)
            }

            ResonantText(
                UpNextPresentation.footerHint(for: upNextSurface),
                style: .labelS,
                color: ResonantColors.OnArt.v40
            )
            .fixedSize()
            .padding(12)
            .accessibilityIdentifier("up-next-footer-hint")
        }
        .foregroundColor(ResonantColors.OnArt.v100)
        .background(ResonantColors.scrimPanel)
        .overlay(Rectangle().stroke(ResonantColors.OnArt.v12, lineWidth: 1))
        .onKeyPress { _ in
            upNextKeyboardNavigation = true
            return .ignored
        }
        .simultaneousGesture(TapGesture().onEnded { upNextKeyboardNavigation = false })
        .accessibilityIdentifier("up-next-editor")
    }

    private var scrubberRow: some View {
        HStack(spacing: 18) {
            ResonantText(ResonantScrubber.formatTime(displayedTime), style: .numeric, color: ResonantColors.OnArt.v55)
                .fixedSize()
            ResonantScrubber(
                currentTime: engine.currentTime,
                duration: engine.duration,
                palette: .onArt,
                draggedTime: $draggedTime,
                currentItemID: engine.currentItem?.id,
                seekRevision: engine.seekRevision,
                onSeek: { time, itemID in
                    ResonantSeekPolicy.seek(to: time, itemID: itemID, engine: engine)
                }
            )
            ResonantText("-\(ResonantScrubber.formatTime(max(0, engine.duration - displayedTime)))", style: .numeric, color: ResonantColors.OnArt.v55)
                .fixedSize()
                .accessibilityIdentifier("now-playing-remaining-time")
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

    private func dropUpNext(_ providers: [NSItemProvider], at destination: Int) -> Bool {
        guard let provider = providers.first else { return false }
        provider.loadObject(ofClass: NSString.self) { value, _ in
            guard let value = value as? NSString, let source = Int(value as String) else { return }
            DispatchQueue.main.async {
                engine.moveUpNext(
                    fromOffsets: IndexSet(integer: source),
                    toOffset: NowPlayingLayout.dropDestination(source: source, destination: destination)
                )
            }
        }
        return true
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
    let isSuppressed: (TimeInterval) -> Bool
    let onEscape: () -> Void

    init(
        isActive: Bool,
        isSuppressed: @escaping (TimeInterval) -> Bool = { _ in false },
        onEscape: @escaping () -> Void
    ) {
        self.isActive = isActive
        self.isSuppressed = isSuppressed
        self.onEscape = onEscape
    }

    final class Coordinator {
        var monitor: Any?
        weak var view: NSView?
        var isSuppressed: (TimeInterval) -> Bool = { _ in false }
        var onEscape: () -> Void = {}
    }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.view = view
        updateMonitor(view, context: context)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.view = nsView
        updateMonitor(nsView, context: context)
    }

    private func updateMonitor(_ view: NSView, context: Context) {
        context.coordinator.isSuppressed = isSuppressed
        context.coordinator.onEscape = onEscape
        if !isActive, let monitor = context.coordinator.monitor {
            NSEvent.removeMonitor(monitor)
            context.coordinator.monitor = nil
        } else if isActive, context.coordinator.monitor == nil {
            let coordinator = context.coordinator
            context.coordinator.monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                guard event.keyCode == 53, let window = coordinator.view?.window,
                      event.window === window, !coordinator.isSuppressed(event.timestamp) else { return event }
                Task { @MainActor in coordinator.onEscape() }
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
