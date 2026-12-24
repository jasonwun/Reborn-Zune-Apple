import SwiftUI

struct ResonantHeroButton: View {
    static func fontSize(forHeight height: CGFloat) -> CGFloat { height == 36 ? 17 : 18 }
    static func horizontalPadding(forHeight height: CGFloat) -> CGFloat { height == 36 ? 16 : 20 }

    let title: String
    let primary: Bool
    let height: CGFloat
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(ResonantFont.display(Self.fontSize(forHeight: height), weight: .medium))
                .foregroundColor(primary ? ResonantColors.onAccent : ResonantColors.ink)
                .padding(.horizontal, Self.horizontalPadding(forHeight: height))
                .frame(height: height)
                .background(primary
                            ? (hovering ? ResonantColors.accentHover : ResonantColors.accent)
                            : (hovering ? ResonantColors.surfaceHover : .clear))
                .overlay {
                    if !primary {
                        Rectangle().strokeBorder(
                            hovering ? ResonantColors.ink2 : ResonantColors.ink.opacity(0.5), lineWidth: 1)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .resonantFocusable()
        .resonantKeyboardActivation(action: action)
        .help(title)
    }
}
