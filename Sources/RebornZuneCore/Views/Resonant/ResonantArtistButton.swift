import SwiftUI

struct ResonantArtistButton: View {
    let name: String
    let font: Font
    let tracking: CGFloat
    let expands: Bool
    let action: () -> Void
    var accessibilityLabel: String?
    var onFocusChange: (Bool) -> Void
    @FocusState private var focused: Bool

    init(
        name: String,
        font: Font,
        tracking: CGFloat,
        expands: Bool,
        action: @escaping () -> Void,
        accessibilityLabel: String? = nil,
        onFocusChange: @escaping (Bool) -> Void = { _ in }
    ) {
        self.name = name
        self.font = font
        self.tracking = tracking
        self.expands = expands
        self.accessibilityLabel = accessibilityLabel
        self.onFocusChange = onFocusChange
        self.action = action
    }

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
        .resonantFocusable(focused: $focused)
        .onChange(of: focused) { _, value in onFocusChange(value) }
        .resonantKeyboardActivation(action: action)
        .help(name)
        .accessibilityLabel(accessibilityLabel ?? name)
    }
}
