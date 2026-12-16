import SwiftUI
import CoreText

public enum ResonantFontFamily: Sendable {
    case display
    case label
    case body
}

public enum ResonantTextTransform: Sendable {
    case asIs
    case lowercase
    case uppercase
}

public enum ResonantTextStyle: String, CaseIterable, Sendable {
    case display1
    case display2
    case display3
    case display4
    case display5
    case title1
    case title2
    case title3
    case labelL
    case labelM
    case labelS
    case numeric
    case body
    case bodyL

    public static func pageTitle(for windowSize: CGSize) -> ResonantTextStyle {
        if windowSize.width >= 1280 {
            return windowSize.height < 720 ? .display2 : .display1
        }
        if windowSize.width >= 1000 {
            return windowSize.height < 720 ? .display3 : .display2
        }
        return windowSize.height < 720 ? .display4 : .display3
    }

    public static func detailTitle(for windowSize: CGSize) -> ResonantTextStyle {
        if windowSize.width >= 1280 {
            return windowSize.height < 720 ? .display3 : .display2
        }
        if windowSize.width >= 1000 {
            return windowSize.height < 720 ? .display4 : .display3
        }
        return windowSize.height < 720 ? .display5 : .display4
    }

    public static func sectionTitle(for windowSize: CGSize) -> ResonantTextStyle {
        windowSize.width < 1000 ? .display5 : .display4
    }

    public var family: ResonantFontFamily {
        switch self {
        case .display1, .display2, .display3, .display4, .display5, .title1, .title2, .title3:
            .display
        case .labelL, .labelM, .labelS, .numeric:
            .label
        case .body, .bodyL:
            .body
        }
    }

    public var usesTabularNumerals: Bool { family == .label }

    public var size: CGFloat {
        switch self {
        case .display1: 128
        case .display2: 96
        case .display3: 72
        case .display4: 48
        case .display5: 32
        case .title1: 24
        case .title2: 20
        case .title3: 17
        case .labelL: 12
        case .labelM: 11
        case .labelS: 10
        case .numeric: 12
        case .body: 13
        case .bodyL: 15
        }
    }

    public var weight: Font.Weight {
        switch self {
        case .display1, .display2: .ultraLight
        case .display3, .display4, .display5: .light
        case .title1, .title2, .numeric, .body, .bodyL: .regular
        case .title3, .labelL, .labelM, .labelS: .medium
        }
    }

    public var lineHeight: CGFloat {
        switch self {
        case .display1: 0.86
        case .display2: 0.88
        case .display3: 0.90
        case .display4: 0.95
        case .display5: 1.0
        case .title1: 1.1
        case .title2: 1.15
        case .title3: 1.2
        case .labelL, .numeric: 1.33
        case .labelM: 1.45
        case .labelS: 1.6
        case .body: 1.54
        case .bodyL: 1.47
        }
    }

    public var trackingEm: Double {
        switch self {
        case .display1: -0.035
        case .display2: -0.03
        case .display3: -0.025
        case .display4: -0.02
        case .display5: -0.015
        case .title1: -0.005
        case .title2, .body, .bodyL: 0
        case .title3: 0.005
        case .numeric: 0.02
        case .labelL: 0.14
        case .labelM: 0.16
        case .labelS: 0.18
        }
    }

    public var transform: ResonantTextTransform {
        switch self {
        case .display1, .display2, .display3, .display4: .lowercase
        case .labelL, .labelM, .labelS: .uppercase
        default: .asIs
        }
    }

    public func containsCJK(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x3040...0x30FF,
                 0x3400...0x4DBF,
                 0x4E00...0x9FFF,
                 0xF900...0xFAFF,
                 0xAC00...0xD7AF,
                 0x20000...0x323AF:
                true
            default:
                false
            }
        }
    }

    public func transformedText(_ text: String) -> String {
        guard !containsCJK(text) else { return text }
        switch transform {
        case .asIs: return text
        case .lowercase: return text.lowercased()
        case .uppercase: return text.uppercased()
        }
    }

    public func trackingPoints(for text: String, size: CGFloat? = nil) -> CGFloat {
        guard !containsCJK(text) else { return 0 }
        return (size ?? self.size) * trackingEm
    }

    public func resolvedWeight(for text: String) -> Font.Weight {
        guard containsCJK(text), weight == .ultraLight || weight == .thin else { return weight }
        return .light
    }

    fileprivate func font(size: CGFloat, text: String) -> Font {
        ResonantFontRegistrar.ensureRegistered()
        let resolvedWeight = resolvedWeight(for: text)
        switch family {
        case .display:
            if containsCJK(text) {
                return .system(size: size, weight: resolvedWeight)
            }
            return ResonantFont.display(size, weight: resolvedWeight)
        case .label:
            return ResonantFont.mono(size, weight: resolvedWeight)
        case .body:
            return .system(size: size, weight: resolvedWeight)
        }
    }

    func appKitFont(size: CGFloat, text: String) -> NSFont {
        ResonantFontRegistrar.ensureRegistered()
        let resolvedWeight = resolvedWeight(for: text)
        guard !containsCJK(text), family == .display else {
            return .systemFont(ofSize: size, weight: nsFontWeight(resolvedWeight))
        }
        let postscriptName: String
        switch resolvedWeight {
        case .ultraLight, .thin: postscriptName = "BarlowCondensed-ExtraLight"
        case .light: postscriptName = "BarlowCondensed-Light"
        case .regular: postscriptName = "BarlowCondensed-Regular"
        case .medium: postscriptName = "BarlowCondensed-Medium"
        default: postscriptName = "BarlowCondensed-SemiBold"
        }
        return NSFont(name: postscriptName, size: size)
            ?? .systemFont(ofSize: size, weight: nsFontWeight(resolvedWeight))
    }

    private func nsFontWeight(_ weight: Font.Weight) -> NSFont.Weight {
        switch weight {
        case .ultraLight: .ultraLight
        case .thin: .thin
        case .light: .light
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        default: .regular
        }
    }
}

public struct ResonantText: View {
    let text: String
    let style: ResonantTextStyle
    let color: Color

    public init(_ text: String, style: ResonantTextStyle, color: Color = ResonantColors.ink) {
        self.text = text
        self.style = style
        self.color = color
    }

    public var body: some View {
        Text(style.transformedText(text))
            .resonantText(style, text: text, color: color)
    }
}

extension View {
    public func resonantText(
        _ style: ResonantTextStyle,
        text: String,
        color: Color = ResonantColors.ink
    ) -> some View {
        modifier(ResonantTextModifier(style: style, text: text, color: color))
    }
}

private struct ResonantTextModifier: ViewModifier {
    let style: ResonantTextStyle
    let text: String
    let color: Color
    @Environment(\.resonantLayout) private var layout

    func body(content: Content) -> some View {
        let scale = style.family == .display ? 1 : layout.textScale
        let scaledSize = style.size * scale
        let size = style.family == .label ? max(10, scaledSize) : scaledSize
        let styled = content
            .font(style.font(size: size, text: text))
            .tracking(style.trackingPoints(for: text, size: size))
            .lineSpacing(size * (style.lineHeight - 1))
            .foregroundColor(color)
        if style.usesTabularNumerals {
            styled.monospacedDigit()
        } else {
            styled
        }
    }
}

enum ResonantFont {
    public static func display(_ size: CGFloat, weight: Font.Weight = .ultraLight) -> Font {
        ResonantFontRegistrar.ensureRegistered()
        let psName: String
        switch weight {
        case .ultraLight, .thin: psName = "BarlowCondensed-ExtraLight"
        case .light: psName = "BarlowCondensed-Light"
        case .regular: psName = "BarlowCondensed-Regular"
        case .medium: psName = "BarlowCondensed-Medium"
        default: psName = "BarlowCondensed-SemiBold"
        }
        return .custom(psName, size: size)
    }

    public static func body(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }

    public static func mono(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        ResonantFontRegistrar.ensureRegistered()
        return .custom("JetBrainsMono-Regular", size: max(10, size)).weight(weight)
    }
}

enum ResonantFontRegistrar {
    private static let registered: Bool = {
        let names = [
            "BarlowCondensed-ExtraLight",
            "BarlowCondensed-Light",
            "BarlowCondensed-Regular",
            "BarlowCondensed-Medium",
            "BarlowCondensed-SemiBold",
            "JetBrainsMono-VariableFont_wght",
        ]
        var ok = true
        for name in names {
            guard let url = Bundle.module.url(forResource: name, withExtension: "ttf") else {
                ok = false
                continue
            }
            var error: Unmanaged<CFError>?
            if !CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) {
                _ = error?.takeRetainedValue()
            }
        }
        return ok
    }()

    static func ensureRegistered() {
        _ = registered
    }
}
