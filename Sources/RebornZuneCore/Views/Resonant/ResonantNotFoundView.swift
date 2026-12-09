import SwiftUI

public struct ResonantNotFoundView: View {
    let itemDescription: String
    let onBack: () -> Void

    public init(itemDescription: String, onBack: @escaping () -> Void) {
        self.itemDescription = itemDescription
        self.onBack = onBack
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ResonantText("not found", style: .display4)
            ResonantText(itemDescription, style: .bodyL, color: ResonantColors.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 540, alignment: .leading)
            ResonantButton("BACK ⌘[", variant: .secondary, size: .m, action: onBack)
                .keyboardShortcut("[", modifiers: .command)
                .accessibilityIdentifier("not-found-back")
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(ResonantColors.paper)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("not-found-view")
    }
}
