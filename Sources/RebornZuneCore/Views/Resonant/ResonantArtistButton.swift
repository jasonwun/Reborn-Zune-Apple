import SwiftUI

struct ResonantArtistButton: View {
    let name: String
    let font: Font
    let tracking: CGFloat
    let expands: Bool
    let action: () -> Void
    var accessibilityLabel: String?

    var body: some View {
        Button(action: action) {
            Text(name)
                .font(font)
                .tracking(tracking)
                .foregroundColor(ResonantColors.ink)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: expands ? .infinity : nil, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .resonantFocusable()
        .resonantKeyboardActivation(action: action)
        .help(name)
        .accessibilityLabel(accessibilityLabel ?? name)
    }
}
