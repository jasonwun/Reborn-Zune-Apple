import CoreGraphics

public enum ResonantSpaceTokens {
    public static let space0: CGFloat = 0
    public static let space1: CGFloat = 4
    public static let space2: CGFloat = 8
    public static let space3: CGFloat = 12
    public static let space4: CGFloat = 16
    public static let space5: CGFloat = 24
    public static let space6: CGFloat = 32
    public static let space7: CGFloat = 48
    public static let space8: CGFloat = 64
    public static let space9: CGFloat = 96
}

public enum ResonantStrokeTokens {
    public static let hairline: CGFloat = 1
    public static let accentBar: CGFloat = 2
}

public enum ResonantDensity {
    case cozy
    case comfortable
    case spacious
}

public struct ResonantSpacing: Sendable {
    public let padX: CGFloat
    public let padY: CGFloat
    public let gap: CGFloat
    public let displaySize: CGFloat

    public static let cozy = ResonantSpacing(
        padX: 56, padY: 48, gap: 24, displaySize: 200
    )
    public static let comfortable = ResonantSpacing(
        padX: 80, padY: 64, gap: 32, displaySize: 240
    )
    public static let spacious = ResonantSpacing(
        padX: 112, padY: 88, gap: 40, displaySize: 280
    )

    public static func `for`(_ density: ResonantDensity) -> ResonantSpacing {
        switch density {
        case .cozy:        return .cozy
        case .comfortable: return .comfortable
        case .spacious:    return .spacious
        }
    }
}
