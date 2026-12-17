import AppKit
import SwiftUI

public struct ResonantScrubberKeyboardRequest: Equatable {
    public var id: UInt = 0
    public var delta: TimeInterval = 0

    public init() {}
}

public struct ResonantScrubberDragSession {
    private var originalTime: TimeInterval?
    private var previewTime: TimeInterval?
    public private(set) var isCancelled = false
    public private(set) var itemID: String?

    public init() {}

    public mutating func begin(currentTime: TimeInterval, itemID: String? = nil, at time: TimeInterval) {
        originalTime = currentTime
        previewTime = time
        self.itemID = itemID
        isCancelled = false
    }

    public mutating func update(to time: TimeInterval) {
        guard originalTime != nil, !isCancelled else { return }
        previewTime = time
    }

    public mutating func end() -> TimeInterval? {
        defer {
            originalTime = nil
            previewTime = nil
            itemID = nil
            isCancelled = false
        }
        return isCancelled ? nil : previewTime
    }

    public mutating func cancel() -> TimeInterval? {
        isCancelled = true
        previewTime = nil
        return originalTime
    }
}

@MainActor
public enum ResonantSeekPolicy {
    public static func seek(to time: TimeInterval, itemID: String?, engine: PlaybackEngine) {
        guard engine.currentItem?.id == itemID else { return }
        engine.seek(to: time)
    }
}

public struct ResonantScrubber: View {
    public enum Palette: Sendable {
        case standard
        case onArt

        var trackColor: Color {
            self == .onArt ? ResonantColors.OnArt.v24 : ResonantColors.ink3
        }

        var tooltipForeground: Color {
            self == .onArt ? ResonantColors.OnArt.v100 : ResonantColors.ink
        }
    }

    public static let restingTrackHeight: CGFloat = 4
    public static let thumbDiameter: CGFloat = 12
    public static let hitTargetHeight: CGFloat = 24

    let currentTime: TimeInterval
    let duration: TimeInterval
    let palette: Palette
    let restHeight: CGFloat
    let activeHeight: CGFloat
    let thumbSize: CGFloat
    let targetHeight: CGFloat
    let thumbTint: Color
    @Binding var draggedTime: TimeInterval?
    let currentItemID: String?
    let onSeek: (TimeInterval, String?) -> Void
    let externalFocus: FocusState<Bool>.Binding?
    let externalKeyboardRequest: Binding<ResonantScrubberKeyboardRequest>?
    let seekRevision: UInt

    @State private var hovering = false
    @State private var hoverLocation: CGPoint?
    @State private var hoverLocationWidth: CGFloat?
    @FocusState private var focused: Bool
    @State private var focusVisibility = ResonantFocusVisibility()
    @State private var dragSession = ResonantScrubberDragSession()

    private var focusBinding: FocusState<Bool>.Binding { externalFocus ?? $focused }

    private var screenshotHoverRequested: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["REBORN_ZUNE_DEBUG_SCRUBBER_HOVER"] == "1"
        #else
        false
        #endif
    }

    public init(
        currentTime: TimeInterval,
        duration: TimeInterval,
        palette: Palette = .standard,
        restingTrackHeight: CGFloat = ResonantScrubber.restingTrackHeight,
        activeTrackHeight: CGFloat = 6,
        thumbDiameter: CGFloat = ResonantScrubber.thumbDiameter,
        hitTargetHeight: CGFloat = ResonantScrubber.hitTargetHeight,
        thumbColor: Color = ResonantColors.accent,
        draggedTime: Binding<TimeInterval?>,
        focused: FocusState<Bool>.Binding? = nil,
        onSeek: @escaping (TimeInterval) -> Void
    ) {
        self.init(
            currentTime: currentTime, duration: duration, palette: palette,
            restingTrackHeight: restingTrackHeight, activeTrackHeight: activeTrackHeight,
            thumbDiameter: thumbDiameter, hitTargetHeight: hitTargetHeight,
            thumbColor: thumbColor, draggedTime: draggedTime, currentItemID: nil,
            focused: focused,
            onSeek: { time, _ in onSeek(time) })
    }

    public init(
        currentTime: TimeInterval,
        duration: TimeInterval,
        palette: Palette = .standard,
        restingTrackHeight: CGFloat = ResonantScrubber.restingTrackHeight,
        activeTrackHeight: CGFloat = 6,
        thumbDiameter: CGFloat = ResonantScrubber.thumbDiameter,
        hitTargetHeight: CGFloat = ResonantScrubber.hitTargetHeight,
        thumbColor: Color = ResonantColors.accent,
        draggedTime: Binding<TimeInterval?>,
        currentItemID: String?,
        keyboardRequest: Binding<ResonantScrubberKeyboardRequest>? = nil,
        seekRevision: UInt = 0,
        focused: FocusState<Bool>.Binding? = nil,
        onSeek: @escaping (TimeInterval, String?) -> Void
    ) {
        self.currentTime = currentTime
        self.duration = duration
        self.palette = palette
        self.restHeight = restingTrackHeight
        self.activeHeight = activeTrackHeight
        self.thumbSize = thumbDiameter
        self.targetHeight = hitTargetHeight
        self.thumbTint = thumbColor
        self._draggedTime = draggedTime
        self.currentItemID = currentItemID
        self.externalFocus = focused
        self.externalKeyboardRequest = keyboardRequest
        self.seekRevision = seekRevision
        self.onSeek = onSeek
    }

    public static func trackHeight(hovering: Bool) -> CGFloat {
        hovering ? 6 : restingTrackHeight
    }

    public static func hitTargetHeight(hovering: Bool) -> CGFloat {
        hitTargetHeight
    }

    public static func isEmphasized(hovering: Bool, dragging: Bool, focused: Bool) -> Bool {
        hovering || dragging || focused
    }

    public static func trackHeight(resting: CGFloat, active: CGFloat, emphasized: Bool) -> CGFloat {
        emphasized ? active : resting
    }

    public static func focusRingSize(
        trackWidth: CGFloat, activeTrackHeight: CGFloat, thumbDiameter: CGFloat
    ) -> CGSize {
        let expansion = 2 + ResonantButtonStyle.focusRingWidth
        return CGSize(
            width: trackWidth + thumbDiameter + 2 * expansion,
            height: max(activeTrackHeight, thumbDiameter) + 2 * expansion)
    }

    public static func isSeekingEnabled(duration: TimeInterval) -> Bool {
        duration.isFinite && duration > 0
    }

    public static func time(at x: CGFloat, width: CGFloat, duration: TimeInterval) -> TimeInterval {
        guard x.isFinite, width.isFinite, width > 0,
              duration.isFinite, duration > 0 else { return 0 }
        return TimeInterval(min(max(x / width, 0), 1)) * duration
    }

    public static func formatTime(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        let hours = total / 3_600
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, (total / 60) % 60, total % 60)
        }
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    public static func accessibilityValue(currentTime: TimeInterval, duration: TimeInterval) -> String {
        "\(formatTime(currentTime)) / \(formatTime(duration))"
    }

    private var displayedTime: TimeInterval { draggedTime ?? currentTime }
    private var seekingEnabled: Bool { Self.isSeekingEnabled(duration: duration) }
    private var emphasized: Bool {
        Self.isEmphasized(
            hovering: hovering, dragging: draggedTime != nil,
            focused: focusBinding.wrappedValue)
    }
    private var displayedProgress: CGFloat {
        guard duration > 0 else { return 0 }
        return CGFloat(min(max(displayedTime / duration, 0), 1))
    }

    public var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let trackHeight = Self.trackHeight(resting: restHeight, active: activeHeight, emphasized: emphasized)
            let focusRingSize = Self.focusRingSize(
                trackWidth: width, activeTrackHeight: trackHeight, thumbDiameter: thumbSize)
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(palette.trackColor)
                    .frame(height: trackHeight)
                Rectangle()
                    .fill(ResonantColors.accent)
                    .frame(width: width * displayedProgress, height: trackHeight)
                Circle()
                    .fill(thumbTint)
                    .frame(width: thumbSize, height: thumbSize)
                    .offset(x: width * displayedProgress - thumbSize / 2)
                    .opacity(emphasized ? 1 : 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .overlay(alignment: .topLeading) {
                if emphasized {
                    let pointerLocation = hoverLocationWidth == width ? hoverLocation : nil
                    let pointerTime = pointerLocation.map {
                        Self.time(at: $0.x, width: width, duration: duration)
                    }
                    let tooltipX = pointerLocation?.x ?? width * displayedProgress
                    let x = min(max(tooltipX, 28), max(28, width - 28))
                    ResonantText(
                        Self.formatTime(pointerTime ?? displayedTime),
                        style: .numeric,
                        color: palette.tooltipForeground
                    )
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(ResonantColors.scrimPanel)
                    .resonantElevatedShadow()
                    .fixedSize()
                    .position(x: x, y: -18)
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("scrubber-hover-time")
                }
            }
            .overlay {
                Rectangle()
                    .strokeBorder(ResonantColors.focusRing, lineWidth: ResonantButtonStyle.focusRingWidth)
                    .frame(width: focusRingSize.width, height: focusRingSize.height)
                    .opacity(focusVisibility.isVisible && focusBinding.wrappedValue ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .overlay {
                ResonantScrubberDragInput(
                    isEnabled: seekingEnabled,
                    onHover: { location in
                        if let location {
                            hoverLocation = location
                            hoverLocationWidth = width
                            hovering = true
                        } else if !screenshotHoverRequested {
                            hoverLocation = nil
                            hoverLocationWidth = nil
                            hovering = false
                        }
                    },
                    onChange: { location in
                        updateDrag(at: location, width: width)
                    },
                    onEnd: { location in
                        endDrag(at: location, width: width)
                    },
                    onCancel: { _ = cancelDrag() }
                )
            }
            .onAppear {
                ResonantFocusInputMonitor.shared.install()
                guard screenshotHoverRequested else { return }
                hoverLocation = CGPoint(x: width * 0.52, y: Self.hitTargetHeight / 2)
                hoverLocationWidth = width
                hovering = true
            }
            .focusable(seekingEnabled)
            .focused(focusBinding)
            .focusEffectDisabled()
            .onChange(of: focusBinding.wrappedValue) { _, newValue in
                focusVisibility.focusChanged(
                    newValue,
                    source: ResonantFocusInputMonitor.shared.focusChangeSource
                )
            }
            .onChange(of: externalKeyboardRequest?.wrappedValue) { _, request in
                if let request { keyboardSeek(by: request.delta) }
            }
            .onChange(of: seekRevision) { _, _ in
                clearHoverPreview()
            }
            .onKeyPress(.escape) {
                guard cancelDrag() else { return .ignored }
                return .handled
            }
            .onKeyPress(.leftArrow) {
                keyboardSeek(by: -5)
                return .handled
            }
            .onKeyPress(.rightArrow) {
                keyboardSeek(by: 5)
                return .handled
            }
            .onKeyPress { _ in
                focusVisibility.keyPressed(focused: focusBinding.wrappedValue)
                return .ignored
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Playback position \(Self.accessibilityValue(currentTime: displayedTime, duration: duration))")
            .accessibilityValue(Self.accessibilityValue(currentTime: displayedTime, duration: duration))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: seek(by: 5)
                case .decrement: seek(by: -5)
                @unknown default: break
                }
            }
            .accessibilityIdentifier("playback-scrubber")
            .animation(.easeInOut(duration: 0.14), value: hovering)
        }
        .frame(height: targetHeight)
        .disabled(!seekingEnabled)
    }

    private func updateDrag(at location: CGPoint, width: CGFloat) {
        focusVisibility.pointerPressed()
        focusBinding.wrappedValue = true
        guard !dragSession.isCancelled else {
            draggedTime = nil
            hoverLocation = nil
            return
        }
        hoverLocation = location
        let time = Self.time(at: location.x, width: width, duration: duration)
        if draggedTime == nil {
            dragSession.begin(currentTime: currentTime, itemID: currentItemID, at: time)
        } else {
            dragSession.update(to: time)
        }
        draggedTime = time
    }

    private func endDrag(at location: CGPoint, width: CGFloat) {
        let wasCancelled = dragSession.isCancelled
        let time = Self.time(at: location.x, width: width, duration: duration)
        dragSession.update(to: time)
        let itemID = dragSession.itemID
        if let committedTime = dragSession.end() {
            onSeek(committedTime, itemID)
        }
        draggedTime = nil
        if wasCancelled {
            hovering = false
            hoverLocation = nil
        }
    }

    private func cancelDrag() -> Bool {
        guard draggedTime != nil, let originalTime = dragSession.cancel() else { return false }
        onSeek(originalTime, dragSession.itemID)
        draggedTime = nil
        hoverLocation = nil
        return true
    }

    private func keyboardSeek(by delta: TimeInterval) {
        clearHoverPreview()
        focusVisibility.keyPressed(focused: focusBinding.wrappedValue)
        seek(by: delta)
    }

    private func clearHoverPreview() {
        hoverLocation = nil
        hoverLocationWidth = nil
    }

    private func seek(by delta: TimeInterval) {
        let target = min(max(displayedTime + delta, 0), max(duration, 0))
        onSeek(target, currentItemID)
    }
}


private struct ResonantScrubberDragInput: NSViewRepresentable {
    let isEnabled: Bool
    let onHover: (CGPoint?) -> Void
    let onChange: (CGPoint) -> Void
    let onEnd: (CGPoint) -> Void
    let onCancel: () -> Void

    final class InputView: NSView {
        var isEnabled = true
        var onHover: (CGPoint?) -> Void = { _ in }
        var onChange: (CGPoint) -> Void = { _ in }
        var onEnd: (CGPoint) -> Void = { _ in }
        var onCancel: () -> Void = {}
        private var trackingArea: NSTrackingArea?

        override var acceptsFirstResponder: Bool { true }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let trackingArea { removeTrackingArea(trackingArea) }
            let area = NSTrackingArea(
                rect: .zero,
                options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil)
            addTrackingArea(area)
            trackingArea = area
        }

        override func hitTest(_ point: NSPoint) -> NSView? {
            isEnabled ? super.hitTest(point) : nil
        }

        override func mouseEntered(with event: NSEvent) {
            onHover(location(for: event))
        }

        override func mouseMoved(with event: NSEvent) {
            onHover(location(for: event))
        }

        override func mouseExited(with event: NSEvent) {
            onHover(nil)
        }

        override func mouseDown(with event: NSEvent) {
            guard isEnabled, event.buttonNumber == 0, let window else { return }
            window.makeFirstResponder(self)
            onChange(location(for: event))
            var cancelled = false
            while true {
                guard let next = window.nextEvent(
                    matching: [.leftMouseDragged, .leftMouseUp, .keyDown],
                    until: .distantFuture, inMode: .eventTracking, dequeue: true) else {
                    onCancel()
                    return
                }
                switch next.type {
                case .keyDown where next.keyCode == 53:
                    if !cancelled {
                        cancelled = true
                        onCancel()
                    }
                case .leftMouseDragged:
                    onChange(location(for: next))
                case .leftMouseUp:
                    onEnd(location(for: next))
                    return
                default:
                    break
                }
            }
        }

        private func location(for event: NSEvent) -> CGPoint {
            convert(event.locationInWindow, from: nil)
        }
    }

    func makeNSView(context: Context) -> InputView {
        let view = InputView()
        view.setAccessibilityElement(false)
        view.setAccessibilityIdentifier("playback-scrubber-input")
        update(view)
        return view
    }

    func updateNSView(_ view: InputView, context: Context) {
        update(view)
    }

    private func update(_ view: InputView) {
        view.isEnabled = isEnabled
        view.onHover = onHover
        view.onChange = onChange
        view.onEnd = onEnd
        view.onCancel = onCancel
    }
}
