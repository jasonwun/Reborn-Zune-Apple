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

    @State private var dragDX: CGFloat = 0
    @Environment(\.resonantLayout) private var layout

    public init(library: ResonantLibrary,
                spacing: ResonantSpacing,
                engine: PlaybackEngine,
                router: ResonantRouter,
                onOpen: @escaping (Album) -> Void,
                onArtist: @escaping (Artist) -> Void,
                onPlayAlbum: ((Album) -> Void)? = nil) {
        self.library = library
        self.spacing = spacing
        self.engine = engine
        self.router = router
        self.onOpen = onOpen
        self.onArtist = onArtist
        self.onPlayAlbum = onPlayAlbum
    }

    fileprivate struct Pick: Identifiable {
        enum Visual {
            case cover(Album)
            case mosaic([CoverArt.Entry])
            case monogram(ArtistMonogram.Entry)
        }
        let id: String
        let eyebrow: String
        let title: String
        let sub: String?
        let meta: String
        let reason: String
        let visual: Visual
        let primaryLabel: String
        let secondaryLabel: String
        let onPrimary: () -> Void
        let onSecondary: () -> Void
        let rail: [(label: String, lines: [String])]
    }

    private var picks: [Pick] {
        return RealLibraryPresentation.homePanels(in: library).map { panel in
            Pick(
                id: "album-\(panel.id)",
                eyebrow: panel.eyebrow,
                title: panel.title,
                sub: panel.subtitle,
                meta: panel.meta,
                reason: panel.reason,
                visual: .cover(panel.album),
                primaryLabel: "▶ Play album",
                secondaryLabel: "View tracks",
                onPrimary: {
                    if let onPlayAlbum { onPlayAlbum(panel.album) }
                    else { engine.setQueue(panel.album.tracks); engine.play() }
                },
                onSecondary: { onOpen(panel.album) },
                rail: panel.details.map { ($0.label, $0.lines) }
            )
        }
    }

    private var idx: Int { router.homePanorama.index }

    /// Width of the next-panel peek strip on the right. A 1440pt-canvas
    /// fossil: scales with `windowScale` (= `displayFontScale` on Mac,
    /// 1.0 on the unwired layout) so the strip keeps its
    /// proportion of the window instead of crowding narrow windows.
    private var peek: CGFloat { 173 * layout.windowScale }

    public var body: some View {
        GeometryReader { geo in
            let containerW = geo.size.width
            let panelW = max(containerW - peek, 100)
            let pks = picks
            let total = pks.count

            // Gesture lives on a stable parent (the ZStack), not on the
            // moving HStack — otherwise SwiftUI computes the drag's
            // coordinate space against the offset-translated view and the
            // drag drifts. The Color.clear hit-target underneath catches
            // pointer events across the entire panorama area (including
            // the peek strip on the right where a panel isn't drawn).
            ZStack(alignment: .bottom) {
                Color.clear
                    .contentShape(Rectangle())

                // Panel strip — natural width is `panels.count * panelW`,
                // which would push the parent ZStack wide enough to
                // center the HUD off-screen (arrows ended up at
                // x ≈ 3760 inside a 6335-wide ZStack). Pinning the
                // strip's layout footprint to `containerW` with leading
                // alignment lets the offset still slide panels visually
                // (overflow is clipped externally) while keeping the
                // ZStack — and so the HUD — at the visible window
                // width, so arrows land at the right edge under the
                // peek where the design puts them.
                HStack(spacing: 0) {
                    ForEach(Array(pks.enumerated()), id: \.element.id) { i, p in
                        HomePickPanel(pick: p, active: i == idx, padX: spacing.padX)
                            .frame(width: panelW, height: geo.size.height)
                            .clipped()
                    }
                }
                .offset(x: -CGFloat(idx) * panelW + dragDX)
                .animation(.timingCurve(0.22, 0.61, 0.36, 1, duration: 0.7), value: idx)
                .frame(width: containerW, height: geo.size.height, alignment: .leading)
                .allowsHitTesting(true)

                hud(total: total)
            }
            .contentShape(Rectangle())
            .modifier(PanoramaDrag(highPriority: !layout.arrangementDriven,
                                   dragDX: $dragDX,
                                   onSwipe: { dx in
                                       if dx < -80 {
                                           router.homePanorama.move(.forward)
                                       } else if dx > 80 {
                                           router.homePanorama.move(.backward)
                                       }
                                   }))
            .background(PanoramaScrollWheel { router.homePanorama.scroll(horizontalDelta: $0) })
            .resonantFocusable()
            .onKeyPress(.leftArrow) {
                router.homePanorama.move(.backward)
                return .handled
            }
            .onKeyPress(.rightArrow) {
                router.homePanorama.move(.forward)
                return .handled
            }
            .padding(ResonantFocusTokens.layoutClearance)
            .clipped()
            .onAppear { router.homePanorama.updatePanelCount(total) }
            .onChange(of: total) { _, count in router.homePanorama.updatePanelCount(count) }
        }
    }

    /// Panorama swipe. On the unwired layout it stays a
    /// high-priority gesture — bit-identical interaction. On macOS
    /// (M15.1) panels can scroll vertically when the composition
    /// exceeds the window height, so the swipe runs as a simultaneous
    /// gesture and only claims horizontal-dominant drags, leaving
    /// vertical drags to the panel's ScrollView.
    private struct PanoramaDrag: ViewModifier {
        let highPriority: Bool
        @Binding var dragDX: CGFloat
        let onSwipe: (CGFloat) -> Void

        func body(content: Content) -> some View {
            if highPriority {
                content.highPriorityGesture(drag)
            } else {
                content.simultaneousGesture(drag)
            }
        }

        private var drag: some Gesture {
            DragGesture(minimumDistance: 8)
                .onChanged { v in
                    let t = v.translation
                    if highPriority || abs(t.width) > abs(t.height) {
                        dragDX = t.width
                    }
                }
                .onEnded { v in
                    let t = v.translation
                    if highPriority || abs(t.width) > abs(t.height) {
                        onSwipe(t.width)
                    }
                    dragDX = 0
                }
        }
    }

    private func hud(total: Int) -> some View {
        HStack {
            HStack(spacing: 18) {
                HStack(spacing: 4) {
                    ResonantText(String(format: "%02d", total == 0 ? 0 : idx + 1), style: .numeric, color: ResonantColors.ink2)
                    ResonantText("/ \(String(format: "%02d", total))", style: .numeric, color: ResonantColors.ink3)
                }
                HStack(spacing: 6) {
                    ForEach(0..<total, id: \.self) { i in
                        Button { router.homePanorama.selectPanel(i) } label: {
                            ZStack {
                                Color.clear
                                Rectangle()
                                    .fill(i == idx ? ResonantColors.accent : ResonantColors.ink3)
                                    .frame(width: i == idx ? 28 : 8, height: 2)
                            }
                            .frame(width: i == idx ? 28 : 12, height: ResonantPanoramaState.pagerHitHeight)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .resonantFocusable()
                        .accessibilityLabel("Go to panel \(i + 1)")
                        .accessibilityIdentifier("home-pager-\(i)")
                    }
                }
            }
            Spacer()
            HStack(spacing: 8) {
                arrowButton(direction: -1, disabled: idx == 0) { router.homePanorama.move(.backward) }
                arrowButton(direction: 1, disabled: idx >= total - 1) { router.homePanorama.move(.forward) }
            }
        }
        .padding(.horizontal, spacing.padX)
        .padding(.bottom, 28)
    }

    private func arrowButton(direction: Int, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            // Background + border live INSIDE the button label so the
            // whole 38×38 square is part of the hit region. With
            // .background applied outside the Button, only the
            // chevron glyph (~12pt) was clickable — click on the
            // visible border or empty interior did nothing.
            // `.contentShape(Rectangle())` makes the hit test explicit.
            ZStack {
                Rectangle()
                    .fill(ResonantColors.paper)
                Rectangle()
                    .strokeBorder(ResonantColors.ink4, lineWidth: 1)
                Image(systemName: direction < 0 ? "chevron.left" : "chevron.right")
                    .font(.system(size: 12, weight: .light))
                    .foregroundColor(ResonantColors.ink)
            }
            .frame(width: 38, height: 38)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.3 : 1)
        .resonantFocusable()
    }
}

private struct HomePickPanel: View {
    let pick: HomeScreen.Pick
    let active: Bool
    let padX: CGFloat

    @Environment(\.resonantLayout) private var layout
    @Environment(\.resonantWindowSize) private var windowSize

    var body: some View {
        // Panel-level GeometryReader so we can place the title block at
        // the top and the cover/meta/rail strip absolutely at the bottom
        // — independent of Spacer behavior in nested padding chains,
        // which collapsed to 0pt in earlier attempts and left the
        // cover riding under the title.
        GeometryReader { geo in
            let innerW = geo.size.width - 2 * padX
            let dScale = layout.displayFontScale
            let hasSub = pick.sub?.isEmpty == false
            let titleStyle = ResonantTextStyle.pageTitle(for: windowSize)
            let titleBudget = 20 * dScale
                + 10 * layout.textScale * 1.35 + 12 * dScale
                + (hasSub ? titleStyle.size * titleStyle.lineHeight + titleStyle.size * 1.12
                          : titleStyle.size * 1.12)
            let minGap = 12 * layout.windowScale
            let hudClear: CGFloat = 66

            if layout.arrangementDriven {
                // M15.1 (macOS): sizes are screen-fixed — NO fit-factor
                // shrink. The rail column stacks under the meta block
                // when the panel is narrow, and when the composition
                // exceeds the panel height the panel scrolls vertically
                // (PivotNav / MiniPlayer / HUD stay pinned).
                let s = dScale
                let stackRail = innerW < 700
                let stripH = 220 * s
                let stripY = max(geo.size.height - 80 - stripH,
                                 titleBudget + minGap)
                let contentH = stripY + stripH + 80
                ScrollView(.vertical, showsIndicators: false) {
                    ZStack(alignment: .topLeading) {
                        titleBlock(scale: s)
                            .frame(width: innerW, alignment: .leading)
                            .offset(x: padX, y: 20 * s)
                        bottomStrip(scale: s, stackRail: stackRail)
                            .frame(width: innerW, height: stripH, alignment: .bottomLeading)
                            .offset(x: padX, y: stripY)
                    }
                    .frame(width: geo.size.width,
                           height: max(geo.size.height, contentH),
                           alignment: .topLeading)
                }
            } else {
                // Unwired layout — legacy M15 R2 path,
                // bit-identical: estimate the painted title height
                // honestly (eyebrow tag at textScale, 12pt gap, 129pt
                // baseline offset + a 1.12em line box per display line),
                // reserve the HUD zone (66pt), and when title + gap +
                // strip don't fit, shrink the whole composition by
                // `fit` instead of letting them overlap. At the 1440pt
                // anchor (and every size where they fit) `fit` == 1.
                let stripH0 = 220 * dScale
                let fit = min(1, (geo.size.height - minGap - hudClear)
                                / (titleBudget + stripH0))
                let s = dScale * max(fit, 0.6)
                let stripH = 220 * s
                let stripY = max(geo.size.height - 80 - stripH,
                                 titleBudget * (s / dScale) + minGap)
                ZStack(alignment: .topLeading) {
                    titleBlock(scale: s)
                        .frame(width: innerW, alignment: .leading)
                        .offset(x: padX, y: 20 * s)
                    bottomStrip(scale: s, stackRail: false)
                        .frame(width: innerW, height: stripH, alignment: .bottomLeading)
                        .offset(x: padX, y: stripY)
                }
            }
        }
        .opacity(active ? 1.0 : 0.55)
        .animation(.timingCurve(0.22, 0.61, 0.36, 1, duration: 0.6), value: active)
    }

    private func titleBlock(scale: CGFloat) -> some View {
        let style = ResonantTextStyle.pageTitle(for: windowSize)
        let subOffsetY = style.size * style.lineHeight
        return VStack(alignment: .leading, spacing: 0) {
            ResonantText(pick.eyebrow, style: .labelS, color: ResonantColors.accent)
                .padding(.leading, 12)
                .padding(.bottom, 12 * scale)
            ZStack(alignment: .topLeading) {
                ResonantText(pick.title, style: style)
                    .lineLimit(1)
                    .fixedSize()
                    .help(pick.title)
                if let sub = pick.sub, !sub.isEmpty {
                    ResonantText(sub, style: style, color: ResonantColors.ink2)
                        .lineLimit(1)
                        .fixedSize()
                        .offset(y: subOffsetY)
                        .help(sub)
                }
            }
            .frame(height: (pick.sub?.isEmpty == false)
                   ? subOffsetY + style.size * 1.12
                   : style.size * 1.12,
                   alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Cover / meta / rail strip. Cover size tracks the panel scale so
    /// the visual hierarchy matches the HUGE TITLE; on macOS (M15.1) the
    /// scale is screen-fixed and the
    /// strip instead reflows: `stackRail` (narrow panels) moves the
    /// rail column under the meta block. The fixed gaps, the meta wrap
    /// cap, and the rail column are 1440pt-canvas fossils that scale
    /// with `windowScale` (1.0 on the unwired layout). The primary meta
    /// line may wrap to two lines (M15 R2, evaluator-sanctioned).
    private func bottomStrip(scale: CGFloat, stackRail: Bool) -> some View {
        let coverSize: CGFloat = 220 * scale
        let elastic = layout.windowScale
        return HStack(alignment: .bottom, spacing: 36 * elastic) {
            visual
                .frame(width: coverSize, height: coverSize)
            VStack(alignment: .leading, spacing: 14) {
                ResonantText(pick.meta, style: .labelS, color: ResonantColors.ink2)
                    .lineLimit(2)
                ResonantText(pick.reason, style: .title2, color: ResonantColors.ink2)
                    .frame(maxWidth: 520 * elastic, alignment: .leading)
                HStack(spacing: 10) {
                    ResonantButton(pick.primaryLabel, variant: .primary, size: .m, action: pick.onPrimary)
                    ResonantButton(pick.secondaryLabel, variant: .secondary, size: .m, action: pick.onSecondary)
                }
                .padding(.top, 4)
                if stackRail { rail }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !stackRail {
                rail
            }
        }
    }

    /// MOOD / BEST FOR-style label+lines column.
    private var rail: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(Array(pick.rail.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: 6) {
                    ResonantText(item.label, style: .labelS, color: ResonantColors.ink2)
                    ForEach(item.lines, id: \.self) { line in
                        ResonantText(line, style: .title2)
                            .lineLimit(1)
                    }
                }
            }
        }
        .frame(width: 200 * layout.windowScale, alignment: .leading)
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private var visual: some View {
        switch pick.visual {
        case .cover(let album):
            CoverArt(entry: album.coverEntry)
        case .mosaic(let entries):
            CoverMosaic(entries: entries)
        case .monogram(let entry):
            ArtistMonogram(entry: entry)
        }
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
            let shifted = event.modifierFlags.contains(.shift)
            let delta: CGFloat
            if abs(horizontal) > abs(vertical) {
                delta = horizontal
            } else if shifted, horizontal == 0 {
                delta = vertical
            } else {
                return event
            }
            guard delta != 0 else { return event }
            let onScroll = coordinator.onScroll
            Task { @MainActor in onScroll?(delta) }
            return nil
        }
    }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        if let monitor = coordinator.monitor {
            NSEvent.removeMonitor(monitor)
        }
        coordinator.monitor = nil
    }
}
