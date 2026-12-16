import SwiftUI

public enum ResonantArtistInitials {
    public static func initials(for name: String) -> String {
        let words = name.split(whereSeparator: \.isWhitespace)
        guard let first = words.first else { return "–" }
        if ResonantTextStyle.display5.containsCJK(String(first)) {
            return String(first.prefix(1))
        }
        if words.count > 1 {
            return words.prefix(2).compactMap { $0.first.map(String.init) }.joined().lowercased()
        }
        return String(first.prefix(2)).lowercased()
    }
}

public struct ArtistInitialsAvatar: View {
    let name: String
    let size: CGFloat

    public init(name: String, size: CGFloat) {
        self.name = name
        self.size = size
    }

    public var body: some View {
        ResonantText(
            ResonantArtistInitials.initials(for: name),
            style: size >= 72 ? .display5 : .title2,
            color: ResonantColors.ink3
        )
        .frame(width: size, height: size)
        .background(ResonantColors.surfaceElevated)
        .accessibilityHidden(true)
    }
}
