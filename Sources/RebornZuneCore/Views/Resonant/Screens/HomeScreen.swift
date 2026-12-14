import AppKit
import SwiftUI

public struct HomeScreen: View {
    let library: ResonantLibrary
    let spacing: ResonantSpacing
    let engine: PlaybackEngine
    let router: ResonantRouter
    let onOpen: (Album) -> Void
    let onArtist: (Artist) -> Void
    let onPlayAlbum: ((Album) -> Void)?
    let isInteractionBlocked: Bool

    @State private var dragDX: CGFloat = 0
    @State private var scrollLockUntil = Date.distantPast
    @FocusState private var homeFocused: Bool
    @FocusState private var focusedPager: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.resonantWindowSize) private var windowSize

    public init(library: ResonantLibrary,
                spacing: ResonantSpacing,
                engine: PlaybackEngine,
                router: ResonantRouter,
                onOpen: @escaping (Album) -> Void,
                onArtist: @escaping (Artist) -> Void,
                onPlayAlbum: ((Album) -> Void)? = nil,
                isInteractionBlocked: Bool = false) {
        self.library = library
        self.spacing = spacing
        self.engine = engine
        self.router = router
        self.onOpen = onOpen
        self.onArtist = onArtist
        self.onPlayAlbum = onPlayAlbum
        self.isInteractionBlocked = isInteractionBlocked
    }

    public var body: some View {
        GeometryReader { _ in
            let metrics = HomeHeroMetrics(windowSize: windowSize)
            let albums = library.albums
            let position = CGFloat(router.homePanorama.position) - dragDX / metrics.panelWidth
            ZStack(alignment: .topLeading) {
                ResonantColors.paper
                ForEach(Array(albums.enumerated()), id: \.element.id) { index, album in
                    let relative = ResonantPanoramaState.relativePosition(index: index, position: position, panelCount: albums.count)
                    if abs(relative) < 1 {
                        HomeHeroBackground(
                            album: album, relativePosition: relative,
                            reduceMotion: reduceMotion, detail: false)
                    }
                }
                HomeHeroShade(detail: false)

                ForEach(Array(albums.enumerated()), id: \.element.id) { index, album in
                    let relative = ResonantPanoramaState.relativePosition(index: index, position: position, panelCount: albums.count)
                    if abs(relative) < 1.99 {
                        let panel = HomeAlbumPanel(
                            album: album, metrics: metrics,
                            relativePosition: relative, reduceMotion: reduceMotion,
                            engine: engine,
                            onOpen: { onOpen(album) },
                            onArtist: {
                                let artist = library.artists.first { $0.name == album.albumArtist }
                                    ?? Artist(id: Artist.makeID(name: album.albumArtist), name: album.albumArtist, albums: [album])
                                onArtist(artist)
                            },
                            onPlay: { onPlayAlbum?(album) ?? play(album) },
                            onViewTracksTab: { focusedPager = 0 })
                        Group {
                            if HomeSlideInteractionPolicy.isInteractive(relativePosition: relative) {
                                panel
                            } else {
                                panel
                                    .focusable(false)
                                    .disabled(true)
                            }
                        }
                        .environment(
                            \.resonantFocusEnabled,
                            HomeSlideInteractionPolicy.isInteractive(relativePosition: relative)
                        )
                        .allowsHitTesting(HomeSlideInteractionPolicy.isInteractive(relativePosition: relative))
                    }
                }

                PivotNav(router: router, spacing: spacing)
                pager(metrics: metrics, total: albums.count)

                Color.clear
                    .frame(width: metrics.peek, height: max(0, windowSize.height - 162))
                    .contentShape(Rectangle())
                    .offset(x: metrics.panelWidth, y: 0)
                    .onTapGesture { move(.forward) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipped()
            .contentShape(Rectangle())
            .highPriorityGesture(panoramaDrag(panelWidth: metrics.panelWidth))
            .background(PanoramaScrollWheel(onScroll: scroll))
            .background(HomeArrowKeyMonitor(
                isBlocked: isInteractionBlocked, onMove: move))
            .resonantFocusable(focused: $homeFocused)
            .onChange(of: router.homeFocusRequestID) { _, _ in homeFocused = true }
            .onKeyPress(.leftArrow) {
                move(.backward)
                return .handled
            }
            .onKeyPress(.rightArrow) {
                move(.forward)
                return .handled
            }
            .onAppear {
                router.homePanorama.updatePanelCount(albums.count)
                router.requestHomeFocus()
                #if DEBUG
                if !router.hasAppliedDebugHomePanel,
                   let raw = ProcessInfo.processInfo.environment["REBORN_ZUNE_DEBUG_HOME_INDEX"],
                   let panel = Int(raw) {
                    router.homePanorama.selectPanel(panel)
                    router.hasAppliedDebugHomePanel = true
                }
                #endif
            }
            .onChange(of: albums.count) { _, count in router.homePanorama.updatePanelCount(count) }
            .animation(
                reduceMotion
                    ? .linear(duration: HomeHeroMotion.duration(reduceMotion: true))
                    : .timingCurve(0.16, 1, 0.3, 1, duration: HomeHeroMotion.duration(reduceMotion: false)),
                value: router.homePanorama.position)
        }
    }

    private func play(_ album: Album) {
        engine.setQueue(album.tracks)
        engine.play()
    }

    private func move(_ direction: ResonantPanoramaState.Direction) {
        router.homePanorama.move(direction)
    }

    private func scroll(_ delta: CGFloat) {
        let now = Date()
        guard now >= scrollLockUntil else { return }
        let previous = router.homePanorama.position
        router.homePanorama.scroll(horizontalDelta: delta)
        if router.homePanorama.position != previous {
            scrollLockUntil = now.addingTimeInterval(0.65)
        }
    }

    private func panoramaDrag(panelWidth: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                dragDX = value.translation.width
            }
            .onEnded { value in
                let distance = value.translation.width
                defer { dragDX = 0 }
                guard abs(distance) > abs(value.translation.height), abs(distance) > 80 else { return }
                let pages = max(1, Int((abs(distance) / panelWidth).rounded()))
                for _ in 0..<pages { move(distance < 0 ? .forward : .backward) }
            }
    }

    private func pager(metrics: HomeHeroMetrics, total: Int) -> some View {
        HStack(spacing: 6) {
            ForEach(0..<total, id: \.self) { index in
                Button {
                    router.homePanorama.selectPanel(index)
                    router.requestHomeFocus()
                } label: {
                    ZStack {
                        Color.clear
                        Rectangle()
                            .fill(index == router.homePanorama.index
                                  ? ResonantColors.accent : ResonantColors.ink.opacity(0.35))
                            .frame(width: index == router.homePanorama.index ? 28 : 8, height: 2)
                    }
                    .frame(width: index == router.homePanorama.index ? 28 : 12,
                           height: ResonantPanoramaState.pagerHitHeight)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .resonantFocusable()
                .focused($focusedPager, equals: index)
                .resonantKeyboardActivation {
                    router.homePanorama.selectPanel(index)
                    router.requestHomeFocus()
                }
                .accessibilityLabel("Go to album \(index + 1)")
                .accessibilityIdentifier("home-pager-\(index)")
            }
        }
        .offset(x: metrics.gutter, y: windowSize.height - (metrics.compact ? 90 : 100) - 14)
    }
}

private struct HomeAlbumPanel: View {
    let album: Album
    let metrics: HomeHeroMetrics
    let relativePosition: CGFloat
    let reduceMotion: Bool
    let engine: PlaybackEngine
    let onOpen: () -> Void
    let onArtist: () -> Void
    let onPlay: () -> Void
    let onViewTracksTab: () -> Void

    private var titleLayout: HomeTitleLayout {
        let split = HomeTitleFitter.split(album.title)
        let isCJK = HomeTitleFitter.containsCJK(split.main)
        let main = isCJK ? split.main : split.main.lowercased()
        return HomeTitleFitter.fit(
            title: main, edition: split.edition, metrics: metrics,
            measure: { text, size, cjk in
                HomeTitleTypography.width(
                    text, size: size, isCJK: cjk,
                    light: cjk || size <= (metrics.compact ? 64 : 104))
            })
    }

    var body: some View {
        let title = titleLayout
        let titleView = HomeHeroTitle(title: album.title, layout: title, metrics: metrics)
        let titleWidth = titleView.measuredWidth
        let detailsX = metrics.gutter + metrics.coverSize + (metrics.compact ? 24 : 32)
        let titleOffset = HomeHeroMotion.offset(
            layer: .title, relativePosition: relativePosition,
            panelWidth: metrics.panelWidth, titleWidth: titleWidth,
            rowIndex: 0, reduceMotion: reduceMotion)
        let coverOffset = HomeHeroMotion.offset(
            layer: .cover, relativePosition: relativePosition,
            panelWidth: metrics.panelWidth, titleWidth: titleWidth,
            rowIndex: 0, reduceMotion: reduceMotion)
        let titleOpacity = HomeHeroMotion.opacity(
            layer: .title, relativePosition: relativePosition,
            rowIndex: 0, reduceMotion: reduceMotion)

        ZStack(alignment: .topLeading) {
            titleView
                .offset(x: metrics.gutter + titleOffset, y: titleView.originY)
                .opacity(titleOpacity)
            CoverArt(entry: album.coverEntry)
                .frame(width: metrics.coverSize, height: metrics.coverSize)
                .offset(x: metrics.gutter + coverOffset, y: metrics.coverTop)
                .opacity(HomeHeroMotion.opacity(
                    layer: .cover, relativePosition: relativePosition,
                    rowIndex: 0, reduceMotion: reduceMotion))
                .accessibilityLabel("\(album.title) cover")

            artist
                .frame(width: metrics.compact ? 440 : 600, height: metrics.artistSize, alignment: .leading)
                .offset(x: detailsX + detailOffset(row: 0, titleWidth: titleWidth),
                        y: metrics.coverTop - (metrics.compact ? 4 : 5))
                .opacity(detailOpacity)

            let rows = HomeTrackRows.rows(for: album.tracks.map(\.title), limit: metrics.trackLimit)
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                trackRow(row)
                    .frame(width: metrics.compact ? 440 : 600,
                           height: metrics.trackLineHeight, alignment: .leading)
                    .offset(x: detailsX + detailOffset(row: index + 1, titleWidth: titleWidth),
                            y: metrics.coverTop + metrics.artistSize
                                + (metrics.compact ? 8 : 12) + CGFloat(index) * metrics.trackLineHeight)
                    .opacity(HomeHeroMotion.opacity(
                        layer: .details, relativePosition: relativePosition,
                        rowIndex: index + 1, reduceMotion: reduceMotion))
            }

            HStack(spacing: 10) {
                ResonantHeroButton(title: "play album", primary: true, height: metrics.buttonHeight, action: onPlay)
                ResonantHeroButton(title: "view tracks", primary: false, height: metrics.buttonHeight, action: onOpen)
                    .onKeyPress { press in
                        guard press.key == KeyEquivalent("\t"),
                              !press.modifiers.contains(.shift) else { return .ignored }
                        onViewTracksTab()
                        return .handled
                    }
            }
            .offset(x: detailsX + detailOffset(row: rows.count + 1, titleWidth: titleWidth),
                    y: metrics.coverTop + metrics.coverSize - metrics.buttonHeight)
            .opacity(HomeHeroMotion.opacity(
                layer: .details, relativePosition: relativePosition,
                rowIndex: rows.count + 1, reduceMotion: reduceMotion))
        }
        .frame(width: metrics.windowSize.width, height: metrics.windowSize.height, alignment: .topLeading)
    }

    private var artist: some View {
        ResonantArtistButton(
            name: album.albumArtist,
            font: HomeTitleFitter.containsCJK(album.albumArtist)
                ? .system(size: metrics.compact ? 24 : 30, weight: .light)
                : ResonantFont.display(metrics.artistSize, weight: .light),
            tracking: HomeTitleFitter.containsCJK(album.albumArtist) ? 0 : -0.01 * metrics.artistSize,
            expands: true,
            action: onArtist,
            accessibilityLabel: "Open artist \(album.albumArtist)"
        )
    }

    private var detailOpacity: Double {
        HomeHeroMotion.opacity(
            layer: .details, relativePosition: relativePosition,
            rowIndex: 0, reduceMotion: reduceMotion)
    }

    private func detailOffset(row: Int, titleWidth: CGFloat) -> CGFloat {
        HomeHeroMotion.offset(
            layer: .details, relativePosition: relativePosition,
            panelWidth: metrics.panelWidth, titleWidth: titleWidth,
            rowIndex: row, reduceMotion: reduceMotion)
    }

    private func trackRow(_ row: HomeTrackRows.Row) -> some View {
        let isCJK = HomeTitleFitter.containsCJK(row.title)
        let playing = row.trackIndex.flatMap { index in
            album.tracks.indices.contains(index) ? album.tracks[index] : nil
        }.map { engine.currentItem?.id == $0.id } == true
        return Text(row.title)
            .font(isCJK
                  ? .system(size: metrics.compact ? 16 : 18, weight: .regular)
                  : ResonantFont.display(metrics.trackSize, weight: .regular))
            .tracking(isCJK ? 0 : metrics.trackSize * 0.005)
            .foregroundColor(
                playing ? ResonantColors.accent
                    : ResonantColors.ink.opacity(row.isMore ? 0.55 : 0.8))
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .leading)
            .help(row.title)
    }
}

enum HomeSlideInteractionPolicy {
    static func isInteractive(relativePosition: CGFloat) -> Bool {
        abs(relativePosition) < 0.01
    }
}

enum HomeArrowKeyPolicy {
    static func direction(forKeyCode keyCode: UInt16) -> ResonantPanoramaState.Direction? {
        switch keyCode {
        case 123: .backward
        case 124: .forward
        default: nil
        }
    }

    static func shouldHandle(
        direction: ResonantPanoramaState.Direction?,
        isTextEditing: Bool,
        isBlocked: Bool
    ) -> Bool {
        direction != nil && !isTextEditing && !isBlocked
    }
}

private struct HomeArrowKeyMonitor: NSViewRepresentable {
    let isBlocked: Bool
    let onMove: (ResonantPanoramaState.Direction) -> Void

    final class Coordinator {
        var monitor: Any?
        weak var view: NSView?
        var isBlocked = false
        var onMove: ((ResonantPanoramaState.Direction) -> Void)?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.view = view
        context.coordinator.isBlocked = isBlocked
        context.coordinator.onMove = onMove
        installMonitor(context.coordinator)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.view = view
        context.coordinator.isBlocked = isBlocked
        context.coordinator.onMove = onMove
    }

    private func installMonitor(_ coordinator: Coordinator) {
        guard coordinator.monitor == nil else { return }
        coordinator.monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let view = coordinator.view, let window = view.window, event.window == window,
                  event.modifierFlags.intersection([.command, .option, .control, .shift]) == [] else {
                return event
            }
            let direction = HomeArrowKeyPolicy.direction(forKeyCode: event.keyCode)
            let responder = window.firstResponder
            let isTextEditing = responder is NSTextView || responder is NSTextField
            guard HomeArrowKeyPolicy.shouldHandle(
                direction: direction, isTextEditing: isTextEditing,
                isBlocked: coordinator.isBlocked), let direction else { return event }
            let onMove = coordinator.onMove
            Task { @MainActor in onMove?(direction) }
            return nil
        }
    }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        if let monitor = coordinator.monitor { NSEvent.removeMonitor(monitor) }
        coordinator.monitor = nil
    }
}

private struct PanoramaScrollWheel: NSViewRepresentable {
    let onScroll: (CGFloat) -> Void

    final class Coordinator {
        var monitor: Any?
        weak var view: NSView?
        var onScroll: ((CGFloat) -> Void)?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.view = view
        context.coordinator.onScroll = onScroll
        installMonitor(context.coordinator)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.view = view
        context.coordinator.onScroll = onScroll
    }

    private func installMonitor(_ coordinator: Coordinator) {
        guard coordinator.monitor == nil else { return }
        coordinator.monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            guard let view = coordinator.view, let window = view.window, event.window == window else {
                return event
            }
            guard event.momentumPhase == [] else { return nil }
            let location = view.convert(event.locationInWindow, from: nil)
            guard view.bounds.contains(location) else { return event }
            let horizontal = event.scrollingDeltaX
            let vertical = event.scrollingDeltaY
            let delta = abs(horizontal) > abs(vertical) ? horizontal : vertical
            guard delta != 0 else { return event }
            let onScroll = coordinator.onScroll
            Task { @MainActor in onScroll?(delta) }
            return nil
        }
    }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        if let monitor = coordinator.monitor { NSEvent.removeMonitor(monitor) }
        coordinator.monitor = nil
    }
}
