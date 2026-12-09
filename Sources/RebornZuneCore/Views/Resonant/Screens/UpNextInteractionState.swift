import Foundation

public enum UpNextSurface: Equatable, Sendable {
    case rail
    case overlay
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
