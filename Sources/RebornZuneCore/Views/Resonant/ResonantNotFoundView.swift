import SwiftUI

public enum ResonantNotFoundLayout {
    public static let iconSize: CGFloat = 36
}

public struct ResonantNotFoundView: View {
    public enum Entity: String, Sendable {
        case album
        case artist
        case playlist
        case genre

        public var eyebrow: String { "\(rawValue.uppercased()) · NOT FOUND" }
        public var headline: String { "this \(rawValue) is gone" }
        public var collectionTitle: String {
            switch self {
            case .genre: "all genres"
            default: "all \(rawValue)s"
            }
        }
    }

    public static let librarySourcesTitle = "library sources…"

    let entity: Entity
    let itemDescription: String
    let onBack: () -> Void
    let onOpenCollection: () -> Void
    let onLibrarySources: (() -> Void)?

    @Environment(\.openSettings) private var openSettings
    @Environment(\.resonantWindowSize) private var windowSize

    public init(
        entity: Entity,
        itemDescription: String,
        onBack: @escaping () -> Void,
        onOpenCollection: @escaping () -> Void,
        onLibrarySources: (() -> Void)? = nil
    ) {
        self.entity = entity
        self.itemDescription = itemDescription
        self.onBack = onBack
        self.onOpenCollection = onOpenCollection
        self.onLibrarySources = onLibrarySources
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: ResonantNotFoundLayout.iconSize, weight: .light))
                .foregroundColor(ResonantColors.ink3)
                .frame(width: ResonantNotFoundLayout.iconSize, height: ResonantNotFoundLayout.iconSize)
                .accessibilityHidden(true)
            ResonantText(entity.eyebrow, style: .labelS, color: ResonantColors.ink2)
                .padding(.top, 20)
                .accessibilityIdentifier("not-found-eyebrow")
            ResonantText(entity.headline, style: .display3)
                .padding(.top, 14)
                .accessibilityIdentifier("not-found-headline")
            ResonantText(itemDescription, style: .bodyL, color: ResonantColors.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 460, alignment: .leading)
                .padding(.top, 14)
            HStack(spacing: 12) {
                ResonantButton("← back", variant: .secondary, size: .m, action: onBack)
                    .keyboardShortcut("[", modifiers: .command)
                    .accessibilityIdentifier("not-found-back")
                ResonantButton(entity.collectionTitle, variant: .ghost, size: .m, action: onOpenCollection)
                    .accessibilityIdentifier("not-found-collection")
                ResonantButton(Self.librarySourcesTitle, variant: .ghost, size: .m) {
                    if let onLibrarySources { onLibrarySources() }
                    else { openSettings() }
                }
                .accessibilityIdentifier("not-found-library-sources")
            }
            .padding(.top, 24)
        }
        .padding(.horizontal, ResonantWindowTokens.gutter(windowWidth: windowSize.width))
        .padding(.vertical, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(ResonantColors.paper)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("not-found-view")
    }
}
