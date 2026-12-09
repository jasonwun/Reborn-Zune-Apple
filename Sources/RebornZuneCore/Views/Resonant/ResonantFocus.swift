import AppKit
import SwiftUI

public enum ResonantFocusTokens {
    public static let ringWidth: CGFloat = 2
    public static let ringOffset: CGFloat = 2
    public static let layoutClearance: CGFloat = 4
}

private struct ResonantFocusable: ViewModifier {
    let externalFocus: FocusState<Bool>.Binding?
    @FocusState private var focused: Bool
    @State private var focusVisible = false

    private var focusBinding: FocusState<Bool>.Binding { externalFocus ?? $focused }

    func body(content: Content) -> some View {
        content
            .focusable()
            .focused(focusBinding)
            .focusEffectDisabled()
            .onChange(of: focusBinding.wrappedValue) { _, newValue in
                focusVisible = newValue
            }
            .onKeyPress { _ in
                focusVisible = focused
                return .ignored
            }
            .simultaneousGesture(TapGesture().onEnded { focusVisible = false })
            .resonantFocusRing(visible: focusVisible)
    }
}

extension View {
    public func resonantFocusable() -> some View {
        modifier(ResonantFocusable(externalFocus: nil))
    }

    public func resonantFocusable(focused: FocusState<Bool>.Binding) -> some View {
        modifier(ResonantFocusable(externalFocus: focused))
    }

    public func resonantFocusRing(visible: Bool) -> some View {
        overlay {
            Rectangle()
                .strokeBorder(ResonantColors.focusRing, lineWidth: ResonantFocusTokens.ringWidth)
                .padding(-(ResonantFocusTokens.ringOffset + ResonantFocusTokens.ringWidth / 2))
                .opacity(visible ? 1 : 0)
                .allowsHitTesting(false)
        }
    }
}

public struct ResonantPlayDisc: View {
    let title: String
    let action: () -> Void

    public init(title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: "play.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(ResonantColors.onAccent)
                .frame(width: 40, height: 40)
                .background(Circle().fill(ResonantColors.accent))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .help(title)
        .resonantFocusable()
    }
}
