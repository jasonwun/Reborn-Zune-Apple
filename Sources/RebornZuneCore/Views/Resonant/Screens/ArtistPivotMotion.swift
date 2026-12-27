import AppKit
import Foundation
import SwiftUI

public enum ArtistGestureExclusion {
    public static let coordinateSpace = "artist-pivot-content"

    public static func allows(at point: CGPoint, regions: [CGRect]) -> Bool {
        !regions.contains { $0.contains(point) }
    }

    public static func allows(
        at point: CGPoint,
        regions: [CGRect],
        coordinateHeight: CGFloat
    ) -> Bool {
        allows(at: CGPoint(x: point.x, y: coordinateHeight - point.y), regions: regions)
    }

    @MainActor
    public static func allows(
        in window: NSWindow,
        at point: CGPoint,
        regions: [CGRect],
        coordinateView: NSView
    ) -> Bool {
        guard coordinateView.window == window else { return false }
        let local = coordinateView.convert(point, from: nil)
        guard coordinateView.bounds.contains(local) else { return false }
        let topLeft = CGPoint(x: local.x, y: coordinateView.bounds.height - local.y)
        return allows(at: topLeft, regions: regions) && allows(in: window, at: point)
    }

    @MainActor
    public static func allows(
        in window: NSWindow,
        at point: CGPoint,
        regions: [CGRect] = [],
        coordinateHeight: CGFloat? = nil
    ) -> Bool {
        let inRegions = coordinateHeight.map {
            allows(at: point, regions: regions, coordinateHeight: $0)
        } ?? allows(at: point, regions: regions)
        guard inRegions, let content = window.contentView else { return false }
        let hit = content.hitTest(content.convert(point, from: nil))
        var current = hit
        while let view = current {
            if view is NSControl || view is NSTextView { return false }
            current = view.superview
        }
        return hit != nil
    }
}

struct ArtistGestureExclusionRegionsKey: PreferenceKey {
    static var defaultValue: [CGRect] { [] }

    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) {
        value.append(contentsOf: nextValue())
    }
}

extension View {
    func artistGestureExcluded() -> some View {
        background(GeometryReader { proxy in
            Color.clear.preference(
                key: ArtistGestureExclusionRegionsKey.self,
                value: [proxy.frame(in: .named(ArtistGestureExclusion.coordinateSpace))])
        })
    }
}

@MainActor
final class ArtistGestureInput {
    weak var view: NSView?
    var regions: [CGRect] = []
    private(set) var mouseSequenceExcluded = false
    private var lastWindowSize: CGSize?

    func updateWindowSize(_ size: CGSize, reset: () -> Void) {
        guard lastWindowSize != size else { return }
        let shouldReset = lastWindowSize != nil
        lastWindowSize = size
        if shouldReset {
            mouseSequenceExcluded = true
            reset()
        }
    }

    func mouseDown(at point: CGPoint, in window: NSWindow) {
        guard let view else {
            mouseSequenceExcluded = true
            return
        }
        mouseSequenceExcluded = !ArtistGestureExclusion.allows(
            in: window, at: point, regions: regions, coordinateView: view)
    }

    func mouseUp() {
        mouseSequenceExcluded = false
    }
}

struct ArtistPivotScrollState {
    private(set) var gesture: ArtistPivotGesture?
    private(set) var isExcluded = false
    private(set) var didBeginHorizontal = false
    private(set) var horizontal: CGFloat = 0
    private(set) var vertical: CGFloat = 0
    var canBegin: Bool { gesture == nil && !isExcluded }

    mutating func begin(excluded: Bool, start: ArtistDetailPivot) {
        isExcluded = excluded
        didBeginHorizontal = false
        horizontal = 0
        vertical = 0
        gesture = excluded ? nil : ArtistPivotGesture(start: start)
    }

    @discardableResult
    mutating func update(
        horizontal deltaX: CGFloat,
        vertical deltaY: CGFloat,
        panelWidth: CGFloat,
        onBegin: () -> Void
    ) -> ArtistPivotGesture.Axis {
        guard !isExcluded, gesture != nil else { return .undecided }
        horizontal += deltaX
        vertical += deltaY
        let axis = gesture?.update(
            horizontal: horizontal, vertical: vertical, panelWidth: panelWidth) ?? .undecided
        if axis == .horizontal, !didBeginHorizontal {
            didBeginHorizontal = true
            onBegin()
        }
        return axis
    }

    mutating func finish(
        phase: NSEvent.Phase,
        onCancel: () -> Void,
        onEnd: (ArtistDetailPivot) -> Void
    ) -> ArtistPivotGesture.Axis? {
        guard phase.contains(.ended) || phase.contains(.cancelled) else { return nil }
        let axis = gesture?.axis ?? .undecided
        if phase.contains(.cancelled) {
            if didBeginHorizontal { onCancel() }
        } else if didBeginHorizontal, let gesture {
            onEnd(gesture.releaseTarget)
        }
        reset()
        return axis
    }

    mutating func cancelForResize() {
        reset()
        isExcluded = true
    }

    mutating func reset() {
        gesture = nil
        isExcluded = false
        didBeginHorizontal = false
        horizontal = 0
        vertical = 0
    }
}

public enum ArtistDetailPivot: String, CaseIterable, Sendable {
    case songs
    case albums

    var index: Double { self == .songs ? 0 : 1 }
}

public enum DetailFocusTarget: Equatable, Sendable {
    case track(String)
    case options(String)
    case album(String)
    case pivot(ArtistDetailPivot)
    case shuffle
    case play
    case addSongs
    case addToQueue
    case addToPlaylist
    case editPlaylist
    case artistCredit
}

public struct ArtistDetailState: Equatable, Sendable {
    public var pivot: ArtistDetailPivot = .songs
    public var songsScrollOffset: CGFloat = 0
    public var albumsScrollOffset: CGFloat = 0
    public var songsVisibleTrackID: String?
    public var focusedAlbumID: String?
    public var focusedTarget: DetailFocusTarget?
    public var trackInteraction = ResonantTrackInteractionState()

    public init() {}

    public mutating func takeSelectionFocus(_ trackID: String) {
        focusedTarget = .track(trackID)
    }

    public mutating func beginPivotTransition(to target: ArtistDetailPivot) {
        if pivot == .songs, target == .albums { albumsScrollOffset = 0 }
        pivot = target
    }
}

public struct AlbumDetailState: Equatable, Sendable {
    public var scrollOffset: CGFloat = 0
    public var focusedTarget: DetailFocusTarget?
    public var trackInteraction = ResonantTrackInteractionState()

    public init() {}

    public mutating func takeSelectionFocus(_ trackID: String) {
        focusedTarget = .track(trackID)
    }
}

public struct PlaylistDetailState: Equatable, Sendable {
    public var scrollOffset: CGFloat = 0
    public var focusedTarget: DetailFocusTarget?
    public var trackInteraction = ResonantTrackInteractionState()

    public init() {}

    public mutating func takeSelectionFocus(_ entryID: String) {
        focusedTarget = .track(entryID)
    }
}

public struct ArtistPivotGesture {
    public enum Axis: Equatable, Sendable {
        case undecided
        case horizontal
        case vertical
    }

    public let start: ArtistDetailPivot
    public private(set) var axis: Axis = .undecided
    public private(set) var position: Double

    public init(start: ArtistDetailPivot) {
        self.start = start
        position = start.index
    }

    @discardableResult
    public mutating func update(
        horizontal: CGFloat,
        vertical: CGFloat,
        panelWidth: CGFloat
    ) -> Axis {
        guard axis != .vertical else { return .vertical }
        if axis == .undecided {
            guard max(abs(horizontal), abs(vertical)) >= 5 else { return .undecided }
            axis = abs(horizontal) > abs(vertical) ? .horizontal : .vertical
        }
        guard axis == .horizontal else { return axis }
        let travel = max(1, panelWidth + 40)
        position = min(1, max(0, start.index - Double(horizontal) / travel))
        return axis
    }

    public var releaseTarget: ArtistDetailPivot {
        switch start {
        case .songs: return position > 0.26 ? .albums : .songs
        case .albums: return position < 0.74 ? .songs : .albums
        }
    }

    public func finalScrollOffset(
        startOffset: CGFloat,
        targetOffset: CGFloat,
        target: ArtistDetailPivot? = nil
    ) -> CGFloat {
        let target = target ?? releaseTarget
        guard start != target else { return startOffset }
        return target == .albums ? 0 : targetOffset
    }

    public mutating func cancel() {
        axis = .undecided
        position = start.index
    }
}

public struct ArtistPivotTransition: Equatable, Sendable {
    public let start: ArtistDetailPivot
    public let startOffset: CGFloat

    public init(start: ArtistDetailPivot, startOffset: CGFloat) {
        self.start = start
        self.startOffset = startOffset
    }

    public func verticalOffset(for panel: ArtistDetailPivot, songsOffset: CGFloat) -> CGFloat {
        ArtistPivotMotion.panelVerticalOffset(
            for: panel, start: start, startOffset: startOffset, songsOffset: songsOffset)
    }
}

public enum ArtistPivotMotion {
    public static let settleDuration: TimeInterval = 8.0 / 14.0

    public static func panelVerticalOffset(
        for panel: ArtistDetailPivot,
        start: ArtistDetailPivot,
        startOffset: CGFloat,
        songsOffset: CGFloat
    ) -> CGFloat {
        guard panel != start else { return 0 }
        return startOffset - (panel == .songs ? songsOffset : 0)
    }

    public static func cancelUnlockedGesture(
        position: inout Double,
        pivot: ArtistDetailPivot,
        gesture: inout ArtistPivotGesture?
    ) {
        gesture?.cancel()
        position = gesture?.position ?? pivot.index
        gesture = nil
    }

    public static func position(
        from: Double,
        to: Double,
        elapsed: TimeInterval,
        reduceMotion: Bool = false
    ) -> Double {
        if reduceMotion || elapsed >= settleDuration { return to }
        let t = 14 * max(0, elapsed)
        return to + (from - to) * (1 + t) * exp(-t)
    }
}
