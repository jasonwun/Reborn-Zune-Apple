import SwiftUI

struct ResonantBackLink: View {
    let destination: String
    let action: () -> Void
    var accessibilityIdentifier: String = "detail-back-button"
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 20, weight: .light))
                Text("back")
                    .font(ResonantFont.display(20, weight: .regular))
            }
            .foregroundColor(hovering ? ResonantColors.ink : ResonantColors.ink.opacity(0.72))
            .frame(height: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .resonantFocusable()
        .resonantKeyboardActivation(action: action)
        .help("Back to \(destination) (⌘[)")
        .accessibilityLabel("Back to \(destination)")
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}

struct ResonantBackRow: View {
    let destination: String
    let action: () -> Void
    var accessibilityIdentifier: String = "detail-back-button"
    @Environment(\.resonantWindowSize) private var windowSize

    var body: some View {
        let gutter = windowSize.width < 1000
            ? ResonantWindowTokens.compactGutter
            : (windowSize.width < 1280 ? ResonantWindowTokens.regularGutter : ResonantWindowTokens.wideGutter)
        HStack {
            ResonantBackLink(
                destination: destination, action: action,
                accessibilityIdentifier: accessibilityIdentifier)
            Spacer()
        }
        .padding(.horizontal, gutter)
        .padding(.top, windowSize.width < 1000 ? 12 : 16)
        .frame(height: windowSize.width < 1000 ? 40 : 44, alignment: .topLeading)
    }
}
