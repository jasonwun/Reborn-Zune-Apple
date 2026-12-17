import Foundation

public struct ResonantPanoramaState: Equatable, Sendable {
    public enum Direction: Sendable {
        case forward
        case backward
    }

    public static let pagerHitHeight: CGFloat = 28

    public private(set) var position: Int
    public private(set) var panelCount: Int

    public var index: Int {
        Self.wrappedIndex(position, panelCount: panelCount)
    }

    public static func wrappedIndex(_ position: Int, panelCount: Int) -> Int {
        guard panelCount > 0 else { return 0 }
        return ((position % panelCount) + panelCount) % panelCount
    }

    public init(index: Int = 0, panelCount: Int) {
        self.panelCount = max(0, panelCount)
        position = min(max(0, index), max(0, self.panelCount - 1))
    }

    public static func relativePosition(index: Int, position: CGFloat, panelCount: Int) -> CGFloat {
        guard panelCount > 0 else { return 0 }
        let count = CGFloat(panelCount)
        let normalizedPosition = position.truncatingRemainder(dividingBy: count)
        var delta = (CGFloat(index) - normalizedPosition).truncatingRemainder(dividingBy: count)
        if delta > count / 2 { delta -= count }
        if delta < -count / 2 { delta += count }
        return delta
    }

    public mutating func updatePanelCount(_ count: Int) {
        let current = index
        panelCount = max(0, count)
        position = panelCount == 0 ? 0 : min(current, panelCount - 1)
    }

    public mutating func normalizePosition() {
        position = index
    }

    public mutating func move(_ direction: Direction) {
        guard panelCount > 1 else { return }
        position += direction == .forward ? 1 : -1
    }

    public mutating func selectPanel(_ panel: Int) {
        guard panelCount > 0 else {
            position = 0
            return
        }
        let target = ((panel % panelCount) + panelCount) % panelCount
        var delta = target - index
        if delta > panelCount / 2 { delta -= panelCount }
        if delta < -panelCount / 2 { delta += panelCount }
        position += delta
    }
}
