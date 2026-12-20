import AppKit
import SwiftUI

enum CollectionDebugFixtures {
    static func isMissing(_ track: Music) -> Bool {
        #if DEBUG
        return ProcessInfo.processInfo.environment["REBORN_ZUNE_DEBUG_MISSING_TRACK"] == track.id
        #else
        return false
        #endif
    }
}

struct CollectionDetailTitle: View {
    let text: String
    let metrics: CollectionDetailMetrics
    let maxWidth: CGFloat

    private var title: CollectionDetailTitleLayout {
        CollectionDetailTitleLayout.fit(text: text, metrics: metrics, maxWidth: maxWidth) { value, size, cjk in
            let style = ResonantTextStyle.display3
            let font = cjk
                ? NSFont.systemFont(ofSize: size, weight: .light)
                : style.appKitFont(size: size, text: value)
            return NSAttributedString(string: value, attributes: [
                .font: font,
                .kern: cjk ? 0 : size * -0.025,
            ]).size().width
        }
    }

    var body: some View {
        Text(title.displayText)
            .font(title.isCJK
                  ? .system(size: title.fontSize, weight: .light)
                  : ResonantFont.display(title.fontSize, weight: .ultraLight))
            .tracking(title.tracking)
            .foregroundColor(ResonantColors.ink)
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(maxWidth: maxWidth, alignment: .leading)
            .frame(height: title.fontSize * (title.isCJK ? 1.24 : 1.12), alignment: .leading)
            .offset(x: title.isCJK ? 0 : -title.fontSize * 0.043)
            .padding(.bottom, 2)
            .help(title.accessibilityLabel)
            .accessibilityLabel(title.accessibilityLabel)
            .accessibilityIdentifier("collection-detail-title")
    }
}

struct CollectionDetailBackground: View {
    let cover: CoverArt.Entry?

    var body: some View {
        ZStack {
            ResonantColors.paper
            if let cover {
                CoverArt(entry: cover, castsShadow: false, preservesSquareAspectRatio: false)
                    .saturation(0.12)
                    .brightness(-0.25)
                    .opacity(0.42)
                LinearGradient(
                    colors: [
                        ResonantColors.paper.opacity(0.50),
                        ResonantColors.paper.opacity(0.82),
                        ResonantColors.paper.opacity(0.92),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct CollectionActionWord: View {
    let title: String
    let height: CGFloat
    let accessibilityID: String?
    let action: () -> Void
    @State private var hovering = false

    init(
        _ title: String,
        height: CGFloat,
        accessibilityID: String? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.height = height
        self.accessibilityID = accessibilityID
        self.action = action
    }

    var body: some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .font(ResonantFont.display(height == 44 ? 21 : 19, weight: .regular))
            .foregroundColor(hovering ? ResonantColors.ink : CollectionTrackRowLayout.secondaryColor.color)
            .frame(height: height)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .resonantFocusable()
            .resonantKeyboardActivation(action: action)
            .accessibilityIdentifier(accessibilityID ?? title.replacingOccurrences(of: " ", with: "-"))
            .help(title)
    }
}

struct CollectionEditPlaylistMenu: View {
    let height: CGFloat
    let onRename: () -> Void
    let onDelete: () -> Void
    var focusRequest: UInt = 0
    var onFocusChange: (Bool) -> Void = { _ in }

    var body: some View {
        AlbumTextMenu(
            title: "edit playlist",
            accessibilityLabel: "Edit playlist",
            accessibilityID: "playlist-edit-menu",
            fontSize: height == 44 ? 21 : 19,
            width: height == 44 ? 100 : 90,
            height: height,
            entries: [
                AlbumMenuEntry(title: "Rename Playlist…", action: onRename),
                AlbumMenuEntry(title: "Delete Playlist…", action: onDelete),
            ],
            rowFocused: false,
            focusRequest: focusRequest,
            onFocusChange: onFocusChange
        )
    }
}
