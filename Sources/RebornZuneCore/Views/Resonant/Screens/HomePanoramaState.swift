import Foundation

public struct ResonantPanoramaState: Equatable, Sendable {
    public enum Direction: Sendable {
        case forward
        case backward
    }

    public static let pagerHitHeight: CGFloat = 28
    public static let scrollPageThreshold: CGFloat = 48

    public private(set) var index: Int
    public private(set) var panelCount: Int
    private var accumulatedScroll: CGFloat = 0

    public init(index: Int = 0, panelCount: Int) {
        self.panelCount = max(0, panelCount)
        self.index = min(max(0, index), max(0, self.panelCount - 1))
    }

    public mutating func updatePanelCount(_ count: Int) {
        panelCount = max(0, count)
        index = min(index, max(0, panelCount - 1))
        accumulatedScroll = 0
    }

    public mutating func move(_ direction: Direction) {
        switch direction {
        case .forward: selectPanel(index + 1)
        case .backward: selectPanel(index - 1)
        }
    }

    public mutating func selectPanel(_ panel: Int) {
        guard panelCount > 0 else {
            index = 0
            accumulatedScroll = 0
            return
        }
        index = min(max(0, panel), panelCount - 1)
        accumulatedScroll = 0
    }

    public mutating func scroll(horizontalDelta: CGFloat) {
        accumulatedScroll += horizontalDelta
        guard abs(accumulatedScroll) >= Self.scrollPageThreshold else { return }
        move(accumulatedScroll > 0 ? .forward : .backward)
    }
}
