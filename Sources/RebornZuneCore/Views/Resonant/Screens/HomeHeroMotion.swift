import CoreGraphics

public enum HomeHeroMotion {
    public enum Layer {
        case background
        case title
        case cover
        case details
    }

    public static func duration(reduceMotion: Bool) -> Double {
        reduceMotion ? 0.08 : 0.9
    }

    public static func offset(
        layer: Layer,
        relativePosition: CGFloat,
        panelWidth: CGFloat,
        titleWidth: CGFloat,
        rowIndex: Int,
        reduceMotion: Bool
    ) -> CGFloat {
        guard !reduceMotion else { return 0 }
        let distance = abs(relativePosition)
        switch layer {
        case .background:
            return relativePosition * 200
        case .title:
            let speed = min(max(((titleWidth + 80) / panelWidth - 0.25) / 0.75, 0.45), 1)
            return lag(relativePosition, factor: speed) * panelWidth
        case .cover:
            return relativePosition * panelWidth
        case .details:
            return relativePosition * panelWidth
                + min(1, distance) * (70 + CGFloat(rowIndex) * 38)
        }
    }

    public static func opacity(
        layer: Layer,
        relativePosition: CGFloat,
        rowIndex: Int,
        reduceMotion: Bool
    ) -> Double {
        let distance = Double(abs(relativePosition))
        if reduceMotion { return max(0, 1 - distance) }
        switch layer {
        case .background:
            return max(0, 1 - distance)
        case .title, .cover:
            return 1 - 0.45 * min(1, distance)
        case .details:
            return max(0, 1 - distance * 1.4)
        }
    }

    private static func lag(_ position: CGFloat, factor: CGFloat) -> CGFloat {
        let distance = abs(position)
        guard distance < 1 else { return position }
        let value = factor * distance + (1 - factor) * distance * distance * distance
        return position < 0 ? -value : value
    }
}
