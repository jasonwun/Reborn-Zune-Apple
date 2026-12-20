import AppKit
import Foundation

public enum ArtistGestureExclusion {
    @MainActor
    public static func allows(in window: NSWindow, at point: CGPoint) -> Bool {
        guard let content = window.contentView else { return false }
        let hit = content.hitTest(content.convert(point, from: nil))
        var current = hit
        let excludedRoles: Set<NSAccessibility.Role> = [
            .button, .popUpButton, .menuButton, .slider,
            .textField, .textArea, .checkBox, .radioButton,
        ]
        while let view = current {
            if view is NSControl || view is NSTextView { return false }
            if let role = view.accessibilityRole(), excludedRoles.contains(role) { return false }
            current = view.superview
        }
        return hit != nil
    }
}

@MainActor
final class ArtistGestureInput {
    weak var view: NSView?
    private(set) var mouseSequenceExcluded = false

    func mouseDown(at point: CGPoint, in window: NSWindow) {
        mouseSequenceExcluded = !ArtistGestureExclusion.allows(in: window, at: point)
    }

    func mouseUp() {
        mouseSequenceExcluded = false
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
    case play
    case addSongs
    case addToQueue
    case editPlaylist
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

    public mutating func beginPivotTransition(to target: ArtistDetailPivot) {
        pivot = target
    }
}

public struct PlaylistDetailState: Equatable, Sendable {
    public var scrollOffset: CGFloat = 0
    public var focusedTarget: DetailFocusTarget?
    public var trackInteraction = ResonantTrackInteractionState()

    public init() {}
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

    public mutating func cancel() {
        axis = .undecided
        position = start.index
    }
}

public enum ArtistPivotMotion {
    public static let settleDuration: TimeInterval = 8.0 / 14.0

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
