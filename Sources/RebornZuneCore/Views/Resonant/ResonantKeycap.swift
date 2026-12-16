import SwiftUI

struct ResonantKeycap: View {
    let text: String
    let onArt: Bool
    let borderWidth: CGFloat

    init(_ text: String, onArt: Bool = false, borderWidth: CGFloat = 1) {
        self.text = text
        self.onArt = onArt
        self.borderWidth = borderWidth
    }

    var body: some View {
        ResonantText(
            text,
            style: .labelS,
            color: onArt ? ResonantColors.OnArt.v55 : ResonantColors.ink2
        )
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .overlay {
            Rectangle().strokeBorder(
                onArt ? ResonantColors.OnArt.v24 : ResonantColors.ink4,
                lineWidth: borderWidth
            )
        }
        .fixedSize()
    }
}
