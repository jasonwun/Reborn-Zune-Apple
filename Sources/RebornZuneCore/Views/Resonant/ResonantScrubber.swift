import AppKit
import SwiftUI

public struct ResonantScrubber: View {
    public enum Palette: Sendable {
        case standard
        case onArt

        var trackColor: Color {
            self == .onArt ? ResonantColors.OnArt.v24 : ResonantColors.ink4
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
    @Binding var draggedTime: TimeInterval?
    let onSeek: (TimeInterval) -> Void
    let externalFocus: FocusState<Bool>.Binding?

    @State private var hovering = false
    @State private var hoverLocation: CGPoint?
    @FocusState private var focused: Bool
    @State private var focusVisibility = ResonantFocusVisibility()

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
        draggedTime: Binding<TimeInterval?>,
        focused: FocusState<Bool>.Binding? = nil,
        onSeek: @escaping (TimeInterval) -> Void
    ) {
        self.currentTime = currentTime
        self.duration = duration
        self.palette = palette
        self.restHeight = restingTrackHeight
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

    public static func time(at x: CGFloat, width: CGFloat, duration: TimeInterval) -> TimeInterval {
        guard x.isFinite, width.isFinite, width > 0,
              duration.isFinite, duration > 0 else { return 0 }
        return TimeInterval(min(max(x / width, 0), 1)) * duration
    }

    public static func formatTime(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private var displayedTime: TimeInterval { draggedTime ?? currentTime }
    private var displayedProgress: CGFloat {
        guard duration > 0 else { return 0 }
        return CGFloat(min(max(displayedTime / duration, 0), 1))
    }

    public var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let trackHeight = hovering || draggedTime != nil ? 6 : restHeight
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(palette.trackColor)
                    .frame(height: trackHeight)
                Rectangle()
                    .fill(ResonantColors.accent)
                    .frame(width: width * displayedProgress, height: trackHeight)
                Circle()
                    .fill(ResonantColors.accent)
                    .frame(width: Self.thumbDiameter, height: Self.thumbDiameter)
                    .offset(x: width * displayedProgress - Self.thumbDiameter / 2)
                    .opacity(hovering || draggedTime != nil ? 1 : 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .topLeading) {
                if let hoverLocation, hovering || draggedTime != nil {
                    let x = min(max(hoverLocation.x, 28), max(28, width - 28))
                    ResonantText(
                        Self.formatTime(Self.time(at: hoverLocation.x, width: width, duration: duration)),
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
                        hoverLocation = value.location
                        draggedTime = Self.time(at: value.location.x, width: width, duration: duration)
                    }
                    .onEnded { value in
                        let time = Self.time(at: value.location.x, width: width, duration: duration)
                        draggedTime = nil
                        onSeek(time)
                    }
            )
            .focusable()
            .focused(focusBinding)
            .focusEffectDisabled()
            .onChange(of: focusBinding.wrappedValue) { _, newValue in
                focusVisibility.focusChanged(
                    newValue,
                    source: ResonantFocusInputMonitor.shared.focusChangeSource
                )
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
            .accessibilityValue(Self.formatTime(displayedTime))
            .accessibilityIdentifier("playback-scrubber")
            .animation(.easeInOut(duration: 0.14), value: hovering)
        }
        .frame(height: Self.hitTargetHeight(hovering: hovering))
    }

    private func seek(by delta: TimeInterval) {
        let target = min(max(displayedTime + delta, 0), max(duration, 0))
        onSeek(target)
    }
}
