import AppKit
import SwiftUI

public struct ResonantButtonAppearance: Equatable, Sendable {
    public let background: ResonantColorValue?
    public let foreground: ResonantColorValue
    public let border: ResonantColorValue?
    public let verticalOffset: CGFloat

    public init(
        background: ResonantColorValue?,
        foreground: ResonantColorValue,
        border: ResonantColorValue?,
        verticalOffset: CGFloat = 0
    ) {
        self.background = background
        self.foreground = foreground
        self.border = border
        self.verticalOffset = verticalOffset
    }
}

public struct ResonantButtonStyle: ButtonStyle {
    public enum Variant: Sendable {
        case primary
        case secondary
        case ghost
    }

    public enum Size: Sendable {
        case s
        case m
        case l

        public var height: CGFloat {
            switch self {
            case .s: 28
            case .m: 36
            case .l: 44
            }
        }

        public var horizontalPadding: CGFloat {
            switch self {
            case .s: 12
            case .m: 20
            case .l: 28
            }
        }

        public var textStyle: ResonantTextStyle {
            self == .l ? .labelL : .labelM
        }
    }

    public static let focusRingWidth: CGFloat = 2
    public static let focusRingOffset: CGFloat = 2

    let variant: Variant
    let size: Size

    public init(_ variant: Variant, size: Size = .m) {
        self.variant = variant
        self.size = size
    }

    public static func appearance(
        for variant: Variant,
        hovering: Bool = false,
        pressed: Bool = false,
        enabled: Bool = true
    ) -> ResonantButtonAppearance {
        guard enabled else {
            return ResonantButtonAppearance(
                background: variant == .primary ? .ink4 : nil,
                foreground: .ink3,
                border: variant == .secondary ? .ink4 : nil
            )
        }
        switch variant {
        case .primary:
            return ResonantButtonAppearance(
                background: pressed ? .accentPressed : hovering ? .accentHover : .accent,
                foreground: .onAccent,
                border: nil,
                verticalOffset: pressed ? 1 : 0
            )
        case .secondary:
            return ResonantButtonAppearance(
                background: pressed ? .surfaceElevated : hovering ? .surfaceHover : nil,
                foreground: .ink,
                border: hovering && !pressed ? .ink2 : .ink4
            )
        case .ghost:
            return ResonantButtonAppearance(
                background: nil,
                foreground: pressed ? .accent : hovering ? .ink : .ink2,
                border: nil
            )
        }
    }

    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false
    @FocusState private var focused: Bool
    @State private var focusVisible = false

    public func makeBody(configuration: Configuration) -> some View {
        let appearance = Self.appearance(
            for: variant,
            hovering: hovering,
            pressed: configuration.isPressed,
            enabled: isEnabled
        )
        configuration.label
            .textCase(.uppercase)
            .resonantText(size.textStyle, color: appearance.foreground.color)
            .padding(.horizontal, size.horizontalPadding)
            .frame(minHeight: size.height)
            .background(appearance.background?.color ?? .clear)
            .overlay {
                if let border = appearance.border {
                    Rectangle().strokeBorder(border.color, lineWidth: 1)
                }
            }
            .offset(y: appearance.verticalOffset)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .focusable()
            .focused($focused)
            .focusEffectDisabled()
            .onChange(of: focused) { _, newValue in
                focusVisible = newValue && NSApp.currentEvent?.type == .keyDown
            }
            .onKeyPress { _ in
                focusVisible = focused
                return .ignored
            }
            .simultaneousGesture(TapGesture().onEnded { focusVisible = false })
            .overlay {
                Rectangle()
                    .strokeBorder(ResonantColors.focusRing, lineWidth: Self.focusRingWidth)
                    .padding(-(Self.focusRingOffset + Self.focusRingWidth / 2))
                    .opacity(focusVisible ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .animation(.easeInOut(duration: 0.14), value: hovering)
            .animation(.easeInOut(duration: 0.08), value: configuration.isPressed)
    }
}

public extension ButtonStyle where Self == ResonantButtonStyle {
    static func resonant(
        _ variant: ResonantButtonStyle.Variant,
        size: ResonantButtonStyle.Size = .m
    ) -> ResonantButtonStyle {
        ResonantButtonStyle(variant, size: size)
    }
}
