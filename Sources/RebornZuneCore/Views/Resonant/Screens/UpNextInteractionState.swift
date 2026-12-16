import Foundation

public enum UpNextSurface: Equatable, Sendable {
    case rail
    case overlay
}

public enum UpNextPresentation {
    public static func headerMeta(durations: [TimeInterval]) -> String {
        let total = durations.reduce(0) { partial, duration in
            partial + (duration.isFinite ? max(0, duration) : 0)
        }
        return "\(durations.count) · \(Int(total) / 60) MIN"
    }

    public static func footerHint(for surface: UpNextSurface) -> String {
        switch surface {
        case .rail: "DRAG TO REORDER · ⌫ REMOVE · ⌘Z UNDO"
        case .overlay: "ESC CLOSE · DRAG TO REORDER"
        }
    }
}

public enum NowPlayingEscapeAction: Equatable, Sendable {
    case dismissUpNext
    case exitNowPlaying
}

/// Open state is independent of width so rail/overlay crossings never close the editor.
public struct UpNextInteractionState: Equatable, Sendable {
    public static let railMinimumWindowWidth = 1200.0

    public private(set) var isOpen = false

    public init() {}

    public func surface(for width: Double) -> UpNextSurface {
        width >= Self.railMinimumWindowWidth ? .rail : .overlay
    }

    public mutating func toggle() {
        isOpen.toggle()
    }

    public mutating func open() {
        isOpen = true
    }

    public mutating func dismissOverlay(at width: Double) {
        guard surface(for: width) == .overlay else { return }
        isOpen = false
    }

    public mutating func handleEscape(at width: Double) -> NowPlayingEscapeAction {
        guard isOpen, surface(for: width) == .overlay else { return .exitNowPlaying }
        isOpen = false
        return .dismissUpNext
    }
}
