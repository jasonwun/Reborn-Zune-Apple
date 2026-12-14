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

public struct ResonantButton: View {
    let title: String
    let variant: ResonantButtonStyle.Variant
    let size: ResonantButtonStyle.Size
    let role: ButtonRole?
    let action: () -> Void

    @FocusState private var focused: Bool
    @State private var focusVisibility = ResonantFocusVisibility()

    var displayTitle: String { size.textStyle.transformedText(title) }
    var tracking: CGFloat { size.textStyle.trackingPoints(for: title) }

    public init(
        _ title: String,
        variant: ResonantButtonStyle.Variant,
        size: ResonantButtonStyle.Size = .m,
        role: ButtonRole? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.variant = variant
        self.size = size
        self.role = role
        self.action = action
    }

    public var body: some View {
        Button(role: role, action: action) {
            Text(displayTitle)
        }
        .buttonStyle(ResonantButtonStyle(variant, size: size, title: title))
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onAppear { ResonantFocusInputMonitor.shared.install() }
        .onChange(of: focused) { _, newValue in
            focusVisibility.focusChanged(
                newValue,
                source: ResonantFocusInputMonitor.shared.focusChangeSource
            )
        }
        .onKeyPress(.space) {
            focusVisibility.keyPressed(focused: focused)
            action()
            return .handled
        }
        .onKeyPress(.return) {
            focusVisibility.keyPressed(focused: focused)
            action()
            return .handled
        }
        .onKeyPress { _ in
            focusVisibility.keyPressed(focused: focused)
            return .ignored
        }
        .simultaneousGesture(TapGesture().onEnded { focusVisibility.pointerPressed() })
        .overlay {
            Rectangle()
                .strokeBorder(ResonantColors.focusRing, lineWidth: ResonantButtonStyle.focusRingWidth)
                .padding(-(ResonantButtonStyle.focusRingOffset + ResonantButtonStyle.focusRingWidth / 2))
                .opacity(focusVisibility.isVisible ? 1 : 0)
                .allowsHitTesting(false)
        }
        .padding(ResonantButtonStyle.focusRingOffset + ResonantButtonStyle.focusRingWidth)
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
    let title: String

    public init(_ variant: Variant, size: Size = .m, title: String) {
        self.variant = variant
        self.size = size
        self.title = title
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

    public func makeBody(configuration: Configuration) -> some View {
        let appearance = Self.appearance(
            for: variant,
            hovering: hovering,
            pressed: configuration.isPressed,
            enabled: isEnabled
        )
        configuration.label
            .resonantText(size.textStyle, text: title, color: appearance.foreground.color)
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
            .animation(.easeInOut(duration: 0.14), value: hovering)
            .animation(.easeInOut(duration: 0.08), value: configuration.isPressed)
    }
}
