import SwiftUI

public struct CollectionDetailMetrics: Equatable, Sendable {
    public let gutter: CGFloat
    public let headingSize: CGFloat
    public let secondaryPivotSize: CGFloat
    public let artSize: CGFloat
    public let headerHeight: CGFloat
    public let spaceBeforeHeader: CGFloat
    public let spaceAfterHeader: CGFloat
    public let actionHeight: CGFloat
    public let completeSongRows: Int

    public init(windowSize: CGSize) {
        let baseHeaderHeight: CGFloat
        let baseHeadingSize: CGFloat
        let minimumHeadingSize: CGFloat
        let artInset: CGFloat
        if windowSize.width < 1000 {
            gutter = 32
            baseHeadingSize = 76
            minimumHeadingSize = 48
            secondaryPivotSize = 30
            baseHeaderHeight = 148
            artInset = 8
            spaceAfterHeader = 22
            actionHeight = 36
        } else if windowSize.width < 1280 {
            gutter = 40
            baseHeadingSize = 102
            minimumHeadingSize = 64
            secondaryPivotSize = 32
            baseHeaderHeight = 192
            artInset = 16
            spaceAfterHeader = 20
            actionHeight = 36
        } else {
            gutter = 56
            baseHeadingSize = 136
            minimumHeadingSize = 80
            secondaryPivotSize = 40
            baseHeaderHeight = 260
            artInset = 16
            spaceAfterHeader = 12
            actionHeight = windowSize.height < 720 ? 36 : 44
        }
        spaceBeforeHeader = 12

        let backHeight: CGFloat = windowSize.width < 1000 ? 40 : 44
        let contentHeight = windowSize.height
            - PivotNavLayout.height(windowWidth: windowSize.width)
            - backHeight
            - ResonantWindowTokens.miniPlayerHeight
        let heightForFourRows = contentHeight - spaceBeforeHeader - spaceAfterHeader - 4 * 56
        headerHeight = min(baseHeaderHeight, max(112, heightForFourRows))
        artSize = max(96, headerHeight - artInset)
        let reducedHeight = headerHeight < baseHeaderHeight
        let shortCap = reducedHeight ? minimumHeadingSize : baseHeadingSize
        let verticalCap = reducedHeight
            ? ((headerHeight - actionHeight - 24 - 12) / 1.06).rounded(.down)
            : baseHeadingSize
        headingSize = max(48, min(baseHeadingSize, shortCap, verticalCap))
        completeSongRows = max(0, Int((contentHeight - spaceBeforeHeader - headerHeight - spaceAfterHeader) / 56))
    }
}

public struct CollectionDetailTitleLayout: Equatable, Sendable {
    public let displayText: String
    public let accessibilityLabel: String
    public let fontSize: CGFloat
    public let tracking: CGFloat
    public let isCJK: Bool

    public static func fit(
        text: String,
        metrics: CollectionDetailMetrics,
        maxWidth: CGFloat,
        measure: (String, CGFloat, Bool) -> CGFloat
    ) -> CollectionDetailTitleLayout {
        let isCJK = ResonantTextStyle.display3.containsCJK(text)
        let displayText = isCJK ? text : text.lowercased()
        let minimum: CGFloat
        let cjkBase: CGFloat
        if metrics.gutter == 32 {
            minimum = 36
            cjkBase = 48
        } else if metrics.gutter == 40 {
            minimum = 48
            cjkBase = 68
        } else {
            minimum = 64
            cjkBase = 96
        }
        let base = isCJK ? min(cjkBase, metrics.headingSize) : metrics.headingSize
        let latinMinimum: CGFloat = metrics.gutter == 32 ? 48 : metrics.gutter == 40 ? 64 : 80
        let floorSize = isCJK ? minimum : min(metrics.headingSize, latinMinimum)
        var candidates: [CGFloat] = [base]
        var size = base - 12
        while size > floorSize {
            candidates.append(size)
            size -= 12
        }
        candidates.append(floorSize)
        let fitted = candidates.first { measure(displayText, $0, isCJK) <= maxWidth } ?? floorSize
        return CollectionDetailTitleLayout(
            displayText: displayText,
            accessibilityLabel: text,
            fontSize: fitted,
            tracking: isCJK ? 0 : fitted * -0.025,
            isCJK: isCJK
        )
    }
}
