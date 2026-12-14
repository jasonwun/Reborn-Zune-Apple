import SwiftUI

public enum ResonantDetailLayout {
    public static let compactHeaderHeight: CGFloat = 56

    public static func isHeaderCollapsed(headerBottom: CGFloat) -> Bool {
        headerBottom <= 0
    }

    public static func alignsHeroActionsWithCoverBottom(compact: Bool, titleLineCount: Int) -> Bool {
        compact && titleLineCount > 1
    }

    public static func fullyVisibleTrackRows(
        viewportHeight: CGFloat,
        compactHeaderVisible: Bool
    ) -> Int {
        let headerHeight = compactHeaderVisible ? compactHeaderHeight : 0
        return max(0, Int((viewportHeight - headerHeight) / ResonantTrackRow.Variant.album.rowHeight))
    }
}
