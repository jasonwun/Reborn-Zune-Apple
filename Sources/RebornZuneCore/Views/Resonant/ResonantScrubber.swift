import AppKit
import SwiftUI

public struct ResonantScrubberDragSession {
    private var originalTime: TimeInterval?
    private var previewTime: TimeInterval?
    public private(set) var isCancelled = false
    public var isActive: Bool { originalTime != nil }

    public init() {}

    public mutating func begin(currentTime: TimeInterval, at time: TimeInterval) {
        originalTime = currentTime
        previewTime = time
        isCancelled = false
    }

    public mutating func update(to time: TimeInterval) {
        guard isActive, !isCancelled else { return }
        previewTime = time
    }

    public func displayedTime(fallback: TimeInterval) -> TimeInterval {
        isCancelled ? fallback : previewTime ?? fallback
    }

    public mutating func end() -> TimeInterval? {
        defer {
            originalTime = nil
            previewTime = nil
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
    let onSeek: (TimeInterval) -> Void
    let externalFocus: FocusState<Bool>.Binding?

    @State private var hovering = false
    @State private var hoverLocation: CGPoint?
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
        self.currentTime = currentTime
        self.duration = duration
        self.palette = palette
        self.restHeight = restingTrackHeight
        self.activeHeight = activeTrackHeight
        self.thumbSize = thumbDiameter
        self.targetHeight = hitTargetHeight
        self.thumbTint = thumbColor
        self._draggedTime = draggedTime
        self.externalFocus = focused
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
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .topLeading) {
                if emphasized {
                    let pointerTime = hoverLocation.map {
                        Self.time(at: $0.x, width: width, duration: duration)
                    }
                    let tooltipX = hoverLocation?.x ?? width * displayedProgress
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
                    .padding(-(ResonantButtonStyle.focusRingOffset + ResonantButtonStyle.focusRingWidth / 2))
                    .opacity(focusVisibility.isVisible && focusBinding.wrappedValue ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .onContinuousHover(coordinateSpace: .local) { phase in
                switch phase {
                case .active(let location):
                    hoverLocation = location
                    hovering = true
                case .ended:
                    guard !screenshotHoverRequested else { return }
                    hoverLocation = nil
                    hovering = false
                }
            }
            .onAppear {
                ResonantFocusInputMonitor.shared.install()
                guard screenshotHoverRequested else { return }
                hoverLocation = CGPoint(x: width * 0.52, y: Self.hitTargetHeight / 2)
                hovering = true
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        focusVisibility.pointerPressed()
                        focusBinding.wrappedValue = true
                        hoverLocation = value.location
                        guard !dragSession.isCancelled else {
                            draggedTime = nil
                            return
                        }
                        let time = Self.time(at: value.location.x, width: width, duration: duration)
                        if draggedTime == nil {
                            dragSession.begin(currentTime: currentTime, at: time)
                        } else {
                            dragSession.update(to: time)
                        }
                        draggedTime = time
                    }
                    .onEnded { value in
                        let time = Self.time(at: value.location.x, width: width, duration: duration)
                        dragSession.update(to: time)
                        if let committedTime = dragSession.end() {
                            onSeek(committedTime)
                        }
                        draggedTime = nil
                    }
            )
            .focusable(seekingEnabled)
            .focused(focusBinding)
            .focusEffectDisabled()
            .onChange(of: focusBinding.wrappedValue) { _, newValue in
                focusVisibility.focusChanged(
                    newValue,
                    source: ResonantFocusInputMonitor.shared.focusChangeSource
                )
            }
            .onKeyPress(.escape) {
                guard draggedTime != nil else { return .ignored }
                _ = dragSession.cancel()
                draggedTime = nil
                hoverLocation = nil
                return .handled
            }
            .onKeyPress(.leftArrow) {
                focusVisibility.keyPressed(focused: focusBinding.wrappedValue)
                seek(by: -5)
                return .handled
            }
            .onKeyPress(.rightArrow) {
                focusVisibility.keyPressed(focused: focusBinding.wrappedValue)
                seek(by: 5)
                return .handled
            }
            .onKeyPress { _ in
                focusVisibility.keyPressed(focused: focusBinding.wrappedValue)
                return .ignored
            }
            .accessibilityLabel("Playback position")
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

    private func seek(by delta: TimeInterval) {
        let target = min(max(displayedTime + delta, 0), max(duration, 0))
        onSeek(target)
    }
}
