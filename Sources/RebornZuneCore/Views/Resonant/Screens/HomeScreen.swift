import AppKit
import ApplicationServices
import QuartzCore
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
    let scrubberGeometry: MiniPlayerScrubberGeometry

    @State private var motion = HomePanoramaMotion()
    @State private var mouseState = HomePanoramaMouseState()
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
                isInteractionBlocked: Bool = false,
                scrubberGeometry: MiniPlayerScrubberGeometry = MiniPlayerScrubberGeometry()) {
        self.library = library
        self.spacing = spacing
        self.engine = engine
        self.router = router
        self.onOpen = onOpen
        self.onArtist = onArtist
        self.onPlayAlbum = onPlayAlbum
        self.isInteractionBlocked = isInteractionBlocked
        self.scrubberGeometry = scrubberGeometry
    }

    public var body: some View {
        GeometryReader { _ in
            let metrics = HomeHeroMetrics(windowSize: windowSize)
            let albums = library.albums
            let position = motion.position
            ZStack(alignment: .topLeading) {
                ResonantColors.paper
                ZStack {
                    ForEach(Array(albums.enumerated()), id: \.element.id) { index, album in
                        let relative = ResonantPanoramaState.relativePosition(index: index, position: position, panelCount: albums.count)
                        if abs(relative) < 1 {
                            HomeHeroBackground(
                                album: album, relativePosition: relative,
                                reduceMotion: reduceMotion, detail: false)
                        }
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
                        let isSelected = index == router.homePanorama.index
                        panel
                            .focusable(isSelected)
                            .disabled(!isSelected)
                            .environment(\.resonantFocusEnabled, isSelected)
                            .allowsHitTesting(isSelected && !motion.isInteracting)
                    }
                }

                PivotNav(router: router, spacing: spacing)
                pager(metrics: metrics, total: albums.count)

            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipped()
            .contentShape(Rectangle())
            .gesture(panoramaDrag(panelWidth: metrics.panelWidth))
            .background(PanoramaScrollWheel(
                shouldExclude: isControlPoint,
                onBegan: beginScroll, onChanged: updateScroll,
                onEnded: endScroll, onCancelled: cancelScroll,
                onPreviewClick: previewClick))
            .background(HomePanoramaDisplayLink(
                isRunning: motion.isAnimating, onFrame: advanceMotion))
            .background(HomeArrowKeyMonitor(
                isBlocked: isInteractionBlocked,
                isCancellable: { mouseState.isActive || motion.isInteracting },
                onMove: move, onCancelled: cancelActiveGesture))
            .resonantFocusable(focused: $homeFocused)
            .onChange(of: router.homeFocusRequestID) { _, _ in homeFocused = true }
            .onChange(of: router.homePanorama.position) { _, target in
                guard target != motion.target else { return }
                motion.retarget(
                    to: target, at: CACurrentMediaTime(), animated: !reduceMotion)
                normalizeSettledMotion()
            }
            .onChange(of: reduceMotion) { _, reduce in
                if reduce { motion.snap(to: motion.target) }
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
                motion.snap(to: router.homePanorama.position)
            }
            .onChange(of: albums.count) { _, count in
                router.homePanorama.updatePanelCount(count)
                motion.snap(to: router.homePanorama.position)
            }
        }
    }

    private func play(_ album: Album) {
        engine.setQueue(album.tracks)
        engine.play()
    }

    private func move(_ direction: ResonantPanoramaState.Direction) {
        guard !motion.isInteracting else { return }
        router.homePanorama.move(direction)
    }

    private func previewClick(at point: CGPoint) {
        let metrics = HomeHeroMetrics(windowSize: windowSize)
        guard !isInteractionBlocked, !motion.isInteracting,
              HomePreviewHitRegion.contains(point, metrics: metrics) else { return }
        move(.forward)
    }

    private func advanceMotion(to time: TimeInterval) {
        let wasAnimating = motion.isAnimating
        motion.advance(to: time, panelCount: library.albums.count)
        if wasAnimating && !motion.isAnimating {
            normalizeSettledMotion()
        }
    }

    private func normalizeSettledMotion() {
        guard !motion.isAnimating, !motion.isInteracting else { return }
        let count = library.albums.count
        let normalized = ResonantPanoramaState.wrappedIndex(motion.target, panelCount: count)
        motion.snap(to: normalized)
        router.homePanorama.normalizePosition()
    }

    private func synchronizeMotionTarget() {
        router.homePanorama.selectPanel(motion.target)
    }

    private func isControlPoint(_ point: CGPoint) -> Bool {
        let metrics = HomeHeroMetrics(windowSize: windowSize)
        if point.y <= (metrics.compact ? 80 : 104) ||
            HomeControlLayout.isBottomControl(pointY: point.y, scrubberFrame: scrubberGeometry.frame) {
            return true
        }
        let pagerFrame = HomePagerLayout.frame(
            metrics: metrics, total: library.albums.count, selectedIndex: router.homePanorama.index)
        if pagerFrame.contains(point) { return true }

        for (index, album) in library.albums.enumerated() {
            let relative = ResonantPanoramaState.relativePosition(
                index: index, position: motion.position, panelCount: library.albums.count)
            guard abs(relative) < 1.99 else { continue }
            let artistFrame = HomeControlLayout.artistFrame(
                metrics: metrics, relativePosition: relative, reduceMotion: reduceMotion)
            if artistFrame.insetBy(dx: -4, dy: -4).contains(point) { return true }

            let rowCount = HomeTrackRows.rows(
                for: album.tracks.map(\.title), limit: metrics.trackLimit).count + 1
            let buttonFrame = HomeControlLayout.buttonFrame(
                metrics: metrics, relativePosition: relative,
                rowCount: rowCount, reduceMotion: reduceMotion)
            if buttonFrame.insetBy(dx: -4, dy: -4).contains(point) { return true }
        }
        return false
    }

    private func beginScroll() {
        guard library.albums.count > 1, !isInteractionBlocked, !motion.isInteracting else { return }
        motion.beginGesture(at: CACurrentMediaTime())
    }

    private func updateScroll(_ horizontalDelta: CGFloat) {
        guard motion.isInteracting else { return }
        let offset = motion.interactionOffset + HomePanoramaScrollPolicy.pageOffset(
            horizontalDelta: horizontalDelta, panelWidth: HomeHeroMetrics(windowSize: windowSize).panelWidth)
        motion.updateGesture(
            offset: offset, at: CACurrentMediaTime(), followsPointer: !reduceMotion)
    }

    private func endScroll() {
        motion.endGesture(at: CACurrentMediaTime(), animated: !reduceMotion)
        synchronizeMotionTarget()
        normalizeSettledMotion()
    }

    private func cancelActiveGesture() {
        guard mouseState.isActive || motion.isInteracting else { return }
        mouseState.cancel()
        cancelScroll()
    }

    private func cancelScroll() {
        motion.cancelGesture(at: CACurrentMediaTime(), animated: !reduceMotion)
        synchronizeMotionTarget()
        normalizeSettledMotion()
    }

    private func panoramaDrag(panelWidth: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                guard library.albums.count > 1, !isControlPoint(value.startLocation),
                      abs(value.translation.width) > abs(value.translation.height) else { return }
                if !mouseState.isActive { mouseState.begin() }
                guard !mouseState.isCancelled else { return }
                let now = CACurrentMediaTime()
                if !motion.isInteracting { motion.beginGesture(at: now) }
                motion.updateGesture(
                    offset: -value.translation.width / panelWidth,
                    at: now, followsPointer: !reduceMotion)
            }
            .onEnded { value in
                defer { mouseState.end() }
                guard motion.isInteracting else { return }
                let now = CACurrentMediaTime()
                motion.updateGesture(
                    offset: -value.translation.width / panelWidth,
                    at: now, followsPointer: !reduceMotion)
                motion.endGesture(at: now, animated: !reduceMotion)
                synchronizeMotionTarget()
                normalizeSettledMotion()
            }
    }

    private func pager(metrics: HomeHeroMetrics, total: Int) -> some View {
        let frame = HomePagerLayout.frame(
            metrics: metrics, total: total, selectedIndex: router.homePanorama.index)
        return HStack(spacing: HomePagerLayout.spacing) {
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
        .offset(x: frame.minX, y: frame.minY)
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

            let artistFrame = HomeControlLayout.artistFrame(
                metrics: metrics, relativePosition: relativePosition, reduceMotion: reduceMotion)
            artist
                .frame(width: artistFrame.width, height: artistFrame.height, alignment: .leading)
                .offset(x: artistFrame.minX, y: artistFrame.minY)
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

            let buttonFrame = HomeControlLayout.buttonFrame(
                metrics: metrics, relativePosition: relativePosition,
                rowCount: rows.count + 1, reduceMotion: reduceMotion)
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
            .offset(x: buttonFrame.minX, y: buttonFrame.minY)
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

enum HomePagerLayout {
    static let spacing: CGFloat = 6

    static func frame(metrics: HomeHeroMetrics, total: Int, selectedIndex: Int) -> CGRect {
        let itemsWidth = (0..<total).reduce(CGFloat(0)) { result, index in
            result + (index == selectedIndex ? 28 : 12)
        }
        return CGRect(
            x: metrics.gutter,
            y: metrics.windowSize.height - (metrics.compact ? 90 : 100) - 14,
            width: itemsWidth + CGFloat(max(0, total - 1)) * spacing,
            height: ResonantPanoramaState.pagerHitHeight)
    }
}

enum HomePreviewHitRegion {
    static func contains(_ point: CGPoint, metrics: HomeHeroMetrics) -> Bool {
        point.x > metrics.panelWidth + metrics.gutter &&
        point.x < metrics.windowSize.width &&
        point.y >= metrics.titleTop &&
        point.y < metrics.coverTop + metrics.coverSize
    }
}

enum HomePreviewClickPolicy {
    struct Session {
        private(set) var start: CGPoint?
        private var isCancelled = false

        mutating func begin(at point: CGPoint) {
            start = point
            isCancelled = false
        }

        mutating func sample(at point: CGPoint) {
            guard let start else { return }
            if hypot(point.x - start.x, point.y - start.y) >= 8 { isCancelled = true }
        }

        mutating func end(
            at point: CGPoint,
            isControlStart: Bool,
            isControlEnd: Bool
        ) -> Bool {
            guard start != nil else { return false }
            sample(at: point)
            defer { start = nil }
            return !isCancelled && !isControlStart && !isControlEnd
        }
    }

    static func shouldAdvance(
        start: CGPoint,
        end: CGPoint,
        isControlStart: Bool,
        isControlEnd: Bool
    ) -> Bool {
        var session = Session()
        session.begin(at: start)
        return session.end(at: end, isControlStart: isControlStart, isControlEnd: isControlEnd)
    }
}

@MainActor
enum HomeControlLayout {
    static func bottomControlStart(scrubberFrame: CGRect) -> CGFloat {
        scrubberFrame.minY
    }

    static func isBottomControl(pointY: CGFloat, scrubberFrame: CGRect) -> Bool {
        !scrubberFrame.isNull && pointY >= bottomControlStart(scrubberFrame: scrubberFrame)
    }

    static func artistFrame(
        metrics: HomeHeroMetrics,
        relativePosition: CGFloat,
        reduceMotion: Bool
    ) -> CGRect {
        let offset = HomeHeroMotion.offset(
            layer: .details, relativePosition: relativePosition, panelWidth: metrics.panelWidth,
            titleWidth: 0, rowIndex: 0, reduceMotion: reduceMotion)
        return CGRect(
            x: metrics.gutter + metrics.coverSize + (metrics.compact ? 24 : 32) + offset,
            y: metrics.coverTop - (metrics.compact ? 4 : 5),
            width: metrics.compact ? 440 : 600, height: metrics.artistSize)
    }

    static func buttonFrame(
        metrics: HomeHeroMetrics,
        relativePosition: CGFloat,
        rowCount: Int,
        reduceMotion: Bool
    ) -> CGRect {
        let offset = HomeHeroMotion.offset(
            layer: .details, relativePosition: relativePosition, panelWidth: metrics.panelWidth,
            titleWidth: 0, rowIndex: rowCount, reduceMotion: reduceMotion)
        return CGRect(
            x: metrics.gutter + metrics.coverSize + (metrics.compact ? 24 : 32) + offset,
            y: metrics.coverTop + metrics.coverSize - metrics.buttonHeight,
            width: 300, height: metrics.buttonHeight)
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
        isBlocked: Bool,
        isRepeat: Bool = false,
        isControlFocused: Bool = false
    ) -> Bool {
        direction != nil && !isTextEditing && !isBlocked && !isRepeat && !isControlFocused
    }
}

enum HomeEscapeKeyPolicy {
    static func shouldHandle(
        isGestureActive: Bool,
        isTextEditing: Bool,
        isControlFocused: Bool,
        isBlocked: Bool
    ) -> Bool {
        isGestureActive && !isTextEditing && !isControlFocused && !isBlocked
    }
}

@MainActor
enum HomeFocusedControlPolicy {
    static func isControlFocused(window: NSWindow) -> Bool {
        if window.firstResponder is NSControl { return true }
        let application = AXUIElementCreateApplication(NSRunningApplication.current.processIdentifier)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(application, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused else { return false }
        let element = focused as! AXUIElement
        var identifier: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXIdentifierAttribute as CFString, &identifier) == .success,
           identifier as? String == "playback-scrubber" {
            return true
        }
        var role: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role) == .success,
           role as? String == kAXSliderRole {
            return true
        }
        return false
    }
}

private struct HomeArrowKeyMonitor: NSViewRepresentable {
    let isBlocked: Bool
    let isCancellable: () -> Bool
    let onMove: (ResonantPanoramaState.Direction) -> Void
    let onCancelled: () -> Void

    final class Coordinator {
        var monitor: Any?
        weak var view: NSView?
        var isBlocked = false
        var isCancellable: (() -> Bool)?
        var onMove: ((ResonantPanoramaState.Direction) -> Void)?
        var onCancelled: (() -> Void)?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.view = view
        context.coordinator.isBlocked = isBlocked
        context.coordinator.isCancellable = isCancellable
        context.coordinator.onMove = onMove
        context.coordinator.onCancelled = onCancelled
        installMonitor(context.coordinator)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.view = view
        context.coordinator.isBlocked = isBlocked
        context.coordinator.isCancellable = isCancellable
        context.coordinator.onMove = onMove
        context.coordinator.onCancelled = onCancelled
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
            let isControlFocused = HomeFocusedControlPolicy.isControlFocused(window: window)
            if event.keyCode == 53, HomeEscapeKeyPolicy.shouldHandle(
                isGestureActive: coordinator.isCancellable?() ?? false,
                isTextEditing: isTextEditing,
                isControlFocused: isControlFocused,
                isBlocked: coordinator.isBlocked) {
                let onCancelled = coordinator.onCancelled
                Task { @MainActor in onCancelled?() }
                return nil
            }
            guard HomeArrowKeyPolicy.shouldHandle(
                direction: direction, isTextEditing: isTextEditing,
                isBlocked: coordinator.isBlocked, isRepeat: event.isARepeat,
                isControlFocused: isControlFocused), let direction else { return event }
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
    let shouldExclude: (CGPoint) -> Bool
    let onBegan: () -> Void
    let onChanged: (CGFloat) -> Void
    let onEnded: () -> Void
    let onCancelled: () -> Void
    let onPreviewClick: (CGPoint) -> Void

    final class Coordinator {
        var monitor: Any?
        weak var view: NSView?
        var shouldExclude: ((CGPoint) -> Bool)?
        var onBegan: (() -> Void)?
        var onChanged: ((CGFloat) -> Void)?
        var onEnded: (() -> Void)?
        var onCancelled: (() -> Void)?
        var onPreviewClick: ((CGPoint) -> Void)?
        var scrollState = HomePanoramaScrollState()
        var wheelEndTask: Task<Void, Never>?
        var clickMonitor: Any?
        var clickSession = HomePreviewClickPolicy.Session()
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        updateCallbacks(context.coordinator)
        context.coordinator.view = view
        installMonitor(context.coordinator)
        let coordinator = context.coordinator
        coordinator.clickMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { event in
            guard let window = view.window, event.window == window else { return event }
            let height = window.contentView?.bounds.height ?? window.frame.height
            let point = CGPoint(x: event.locationInWindow.x, y: height - event.locationInWindow.y)
            if event.type == .leftMouseDown {
                coordinator.clickSession.begin(at: point)
                return event
            }
            if event.type == .leftMouseDragged {
                coordinator.clickSession.sample(at: point)
                return event
            }
            let isControlStart = coordinator.clickSession.start.map {
                coordinator.shouldExclude?($0) == true
            } ?? false
            guard coordinator.clickSession.end(
                at: point, isControlStart: isControlStart,
                isControlEnd: coordinator.shouldExclude?(point) == true) else { return event }
            let onPreviewClick = coordinator.onPreviewClick
            Task { @MainActor in onPreviewClick?(point) }
            return event
        }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.view = view
        updateCallbacks(context.coordinator)
    }

    private func updateCallbacks(_ coordinator: Coordinator) {
        coordinator.shouldExclude = shouldExclude
        coordinator.onBegan = onBegan
        coordinator.onChanged = onChanged
        coordinator.onEnded = onEnded
        coordinator.onCancelled = onCancelled
        coordinator.onPreviewClick = onPreviewClick
    }

    private func installMonitor(_ coordinator: Coordinator) {
        guard coordinator.monitor == nil else { return }
        coordinator.monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            guard let view = coordinator.view, let window = view.window, event.window == window else {
                return event
            }
            let horizontal = event.scrollingDeltaX
            let action = coordinator.scrollState.process(
                horizontal: horizontal, vertical: event.scrollingDeltaY,
                phase: scrollPhase(event.phase),
                momentum: event.momentumPhase.isEmpty ? nil : scrollPhase(event.momentumPhase))
            switch action {
            case .ignore:
                return nil
            case .passThrough:
                return event
            case .cancelAndPass:
                let onCancelled = coordinator.onCancelled
                Task { @MainActor in onCancelled?() }
                return event
            default:
                break
            }

            if action == .begin {
                let location = view.convert(event.locationInWindow, from: nil)
                if !view.bounds.isEmpty {
                    guard view.bounds.contains(location) else {
                        coordinator.scrollState.endPhaseless()
                        return event
                    }
                } else if let contentView = window.contentView {
                    let location = contentView.convert(event.locationInWindow, from: nil)
                    let bounds = contentView.bounds.insetBy(
                        dx: 0, dy: ResonantWindowTokens.miniPlayerHeight / 2)
                    guard bounds.contains(location) else {
                        coordinator.scrollState.endPhaseless()
                        return event
                    }
                }
                let contentHeight = window.contentView?.bounds.height ?? window.frame.height
                let point = CGPoint(x: event.locationInWindow.x, y: contentHeight - event.locationInWindow.y)
                if coordinator.shouldExclude?(point) == true {
                    coordinator.scrollState.endPhaseless()
                    return event
                }
                if let hit = window.contentView?.hitTest(event.locationInWindow), isInteractiveControl(hit) {
                    coordinator.scrollState.endPhaseless()
                    return event
                }
            }

            let size = view.bounds.isEmpty ? window.contentView?.bounds.size ?? view.frame.size : view.bounds.size
            let lineHeight = HomeHeroMetrics(windowSize: size).trackLineHeight
            let points = HomePanoramaScrollPolicy.pointDelta(
                horizontalDelta: horizontal,
                hasPreciseScrollingDeltas: event.hasPreciseScrollingDeltas,
                lineHeight: lineHeight)
            switch action {
            case .begin:
                let onBegan = coordinator.onBegan
                Task { @MainActor in onBegan?() }
                sendChanged(points, coordinator: coordinator)
                if event.phase.isEmpty { scheduleWheelEnd(coordinator) }
            case .change:
                sendChanged(points, coordinator: coordinator)
                if event.phase.isEmpty { scheduleWheelEnd(coordinator) }
            case .end:
                sendChanged(points, coordinator: coordinator)
                let onEnded = coordinator.onEnded
                Task { @MainActor in onEnded?() }
            case .cancel:
                coordinator.wheelEndTask?.cancel()
                let onCancelled = coordinator.onCancelled
                Task { @MainActor in onCancelled?() }
            default:
                break
            }
            return nil
        }
    }

    private func scrollPhase(_ phase: NSEvent.Phase) -> HomePanoramaScrollPhase {
        if phase.contains(.cancelled) { return .cancelled }
        if phase.contains(.ended) { return .ended }
        if phase.contains(.began) { return .began }
        if phase.contains(.stationary) { return .stationary }
        return .changed
    }

    private func sendChanged(_ points: CGFloat, coordinator: Coordinator) {
        guard points != 0 else { return }
        let onChanged = coordinator.onChanged
        Task { @MainActor in onChanged?(points) }
    }

    private func isInteractiveControl(_ view: NSView) -> Bool {
        var current: NSView? = view
        while let view = current {
            if view is NSControl || view is NSTextView { return true }
            current = view.superview
        }
        return false
    }

    private func scheduleWheelEnd(_ coordinator: Coordinator) {
        coordinator.wheelEndTask?.cancel()
        coordinator.wheelEndTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(90))
            guard !Task.isCancelled else { return }
            coordinator.scrollState.endPhaseless()
            coordinator.onEnded?()
        }
    }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        if let monitor = coordinator.monitor { NSEvent.removeMonitor(monitor) }
        coordinator.monitor = nil
        if let monitor = coordinator.clickMonitor { NSEvent.removeMonitor(monitor) }
        coordinator.clickMonitor = nil
        coordinator.clickSession = HomePreviewClickPolicy.Session()
        coordinator.wheelEndTask?.cancel()
    }
}

private struct HomePanoramaDisplayLink: NSViewRepresentable {
    let isRunning: Bool
    let onFrame: (TimeInterval) -> Void

    @MainActor final class Coordinator: NSObject {
        var link: CADisplayLink?
        var onFrame: ((TimeInterval) -> Void)?

        func start(on screen: NSScreen?) {
            guard link == nil, let screen else { return }
            link = screen.displayLink(target: self, selector: #selector(fire(_:)))
            link?.add(to: .main, forMode: .common)
        }

        func stop() {
            link?.invalidate()
            link = nil
        }

        @objc nonisolated func fire(_: CADisplayLink) {
            MainActor.assumeIsolated { onFrame?(CACurrentMediaTime()) }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        context.coordinator.onFrame = onFrame
        return NSView()
    }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.onFrame = onFrame
        if isRunning {
            context.coordinator.start(on: view.window?.screen ?? NSScreen.main)
        } else {
            context.coordinator.stop()
        }
    }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        coordinator.stop()
    }
}
