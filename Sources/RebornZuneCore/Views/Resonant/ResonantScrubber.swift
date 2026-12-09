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
    @Binding var draggedTime: TimeInterval?
    let onSeek: (TimeInterval) -> Void

    @State private var hovering = false
    @State private var hoverLocation: CGPoint?
    @FocusState private var focused: Bool
    @State private var focusVisible = false

    public init(
        currentTime: TimeInterval,
        duration: TimeInterval,
        palette: Palette = .standard,
        draggedTime: Binding<TimeInterval?>,
        onSeek: @escaping (TimeInterval) -> Void
    ) {
        self.currentTime = currentTime
        self.duration = duration
        self.palette = palette
        self._draggedTime = draggedTime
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
            let trackHeight = Self.trackHeight(hovering: hovering || draggedTime != nil)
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
                    .shadow(color: .black.opacity(0.55), radius: 64, x: 0, y: 24)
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
                    .opacity(focusVisible ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .onContinuousHover(coordinateSpace: .local) { phase in
                switch phase {
                case .active(let location):
                    hoverLocation = location
                    hovering = true
                case .ended:
                    hoverLocation = nil
                    hovering = false
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        focusVisible = false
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
            .focused($focused)
            .focusEffectDisabled()
            .onChange(of: focused) { _, newValue in
                focusVisible = newValue && NSApp.currentEvent?.type == .keyDown
            }
            .onKeyPress(.leftArrow) {
                focusVisible = focused
                seek(by: -5)
                return .handled
            }
            .onKeyPress(.rightArrow) {
                focusVisible = focused
                seek(by: 5)
                return .handled
            }
            .onKeyPress { _ in
                focusVisible = focused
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
