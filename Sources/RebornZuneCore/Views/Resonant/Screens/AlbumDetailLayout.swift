import AppKit
import CoreGraphics
import CoreText
import Foundation

enum AlbumEditionPlacement: Equatable, Sendable {
    case standalone
    case inline
    case omitted
}

struct AlbumHeaderPlan: Equatable, Sendable {
    let windowSize: CGSize
    let isCompact: Bool
    let backBottom: CGFloat
    let budget: CGFloat
    let coverSize: CGFloat
    let headerHeight: CGFloat
    let columnGap: CGFloat
    let titleWidth: CGFloat
    let rightColumnX: CGFloat
    let actionRowWidth: CGFloat
    let titleLayout: HomeTitleLayout
    let editionPlacement: AlbumEditionPlacement
    let inlineEdition: String?
    let fullEdition: String?
    let accessibilityTitle: String
    let showsMetadata: Bool
    let combinesArtistAndActions: Bool
    let metadataBottomPadding: CGFloat
    let editionTopGap: CGFloat
    let editionFontSize: CGFloat
    let editionLineHeight: CGFloat

    var gutter: CGFloat { ResonantWindowTokens.gutter(windowWidth: windowSize.width) }

    var actionHeight: CGFloat { AlbumDetailActionLayout.buttonSize(windowSize: windowSize) }

    var secondaryFontSize: CGFloat { AlbumDetailActionLayout.secondaryFontSize(windowWidth: windowSize.width) }

    var playlistButtonWidth: CGFloat { AlbumDetailActionLayout.playlistButtonWidth(windowSize: windowSize) }

    var standaloneEditionFullText: String? {
        guard editionPlacement == .standalone else { return nil }
        return fullEdition ?? titleLayout.edition
    }

    var inlineEditionFullText: String? {
        guard editionPlacement == .inline else { return nil }
        return fullEdition ?? inlineEdition
    }

    var spaceBeforeHeader: CGFloat {
        AlbumDetailLayout.spaceBeforeHeader(windowSize: windowSize)
    }

    var spaceAfterHeader: CGFloat {
        AlbumDetailLayout.spaceAfterHeader(windowSize: windowSize)
    }

    var coverFrame: CGRect {
        let y = isCompact
            ? backBottom + (headerHeight - coverSize)
            : backBottom + spaceBeforeHeader
        return CGRect(x: gutter, y: y, width: coverSize, height: coverSize)
    }

    var actionRowBottom: CGFloat {
        backBottom + spaceBeforeHeader + headerHeight
    }

    var actionRowTop: CGFloat { actionRowBottom - actionHeight }

    var firstRowTop: CGFloat { actionRowBottom + spaceAfterHeader }

    var fifthRowBottom: CGFloat { firstRowTop + 5 * 56 }
}

enum AlbumDetailLayout {
    static let miniPlayerReserve: CGFloat = 72
    static let songRowHeight: CGFloat = 56
    static let reservedSongRows: CGFloat = 5
    static let titleActionGap: CGFloat = 12
    static let compactColumnGap: CGFloat = 24
    static let wideColumnGap: CGFloat = 32
    static let coverMaximum: CGFloat = 144

    static func isCompact(windowSize: CGSize) -> Bool {
        windowSize.width < 1000 || windowSize.height < 800
    }

    static func backLinkTop(windowSize: CGSize) -> CGFloat {
        PivotNavLayout.height(windowWidth: windowSize.width) + (windowSize.width < 1000 ? 12 : 16)
    }

    static func backBottom(windowSize: CGSize) -> CGFloat {
        backLinkTop(windowSize: windowSize) + 28
    }

    static func availableHeaderBudget(windowSize: CGSize) -> CGFloat {
        windowSize.height - miniPlayerReserve - reservedSongRows * songRowHeight
            - backBottom(windowSize: windowSize)
    }

    static func coverSize(windowSize: CGSize) -> CGFloat {
        guard isCompact(windowSize: windowSize) else { return 288 }
        return min(coverMaximum, max(0, availableHeaderBudget(windowSize: windowSize)))
    }

    static func spaceBeforeHeader(windowSize: CGSize) -> CGFloat {
        isCompact(windowSize: windowSize) ? 0 : 20
    }

    static func spaceAfterHeader(windowSize: CGSize) -> CGFloat {
        isCompact(windowSize: windowSize) ? 0 : 28
    }

    static func showsStandaloneDiscHeading(windowSize: CGSize) -> Bool {
        !isCompact(windowSize: windowSize)
    }

    static func inlineDiscNumber(
        for row: AlbumTrackPresentation,
        windowSize: CGSize
    ) -> Int? {
        guard isCompact(windowSize: windowSize), row.discHeading != nil else { return nil }
        return row.track.discNumber ?? 1
    }

    static func usesLightTitleWeight(size: CGFloat, isCJK: Bool, compact: Bool) -> Bool {
        isCJK || size <= (compact ? 64 : 104)
    }

    static func measureActionText(_ text: String, size: CGFloat) -> CGFloat {
        ResonantFontRegistrar.ensureRegistered()
        let psName = text == "play album" ? "BarlowCondensed-Medium" : "BarlowCondensed-Regular"
        let font = NSFont(name: psName, size: size) ?? .systemFont(ofSize: size)
        return NSAttributedString(string: text, attributes: [.font: font]).size().width
    }

    static func pixelCeil(_ width: CGFloat, scale: CGFloat) -> CGFloat {
        ceil(width * scale - 0.0001) / scale
    }

    static func actionRowWidth(
        windowSize: CGSize,
        hasPlaylistActions: Bool,
        pixelScale: CGFloat = NSScreen.main?.backingScaleFactor ?? 2,
        measure: ((String, CGFloat) -> CGFloat)? = nil
    ) -> CGFloat {
        let measureLabel = measure ?? { AlbumDetailLayout.measureActionText($0, size: $1) }
        let actionHeight = AlbumDetailActionLayout.buttonSize(windowSize: windowSize)
        let secondarySize = AlbumDetailActionLayout.secondaryFontSize(windowWidth: windowSize.width)
        let playlistBox = AlbumDetailActionLayout.playlistButtonWidth(windowSize: windowSize)
        let playSize = ResonantHeroButton.fontSize(forHeight: actionHeight)
        let playPadding = ResonantHeroButton.horizontalPadding(forHeight: actionHeight) * 2
        let play = pixelCeil(measureLabel("play album", playSize) + playPadding, scale: pixelScale)
        let shuffle = pixelCeil(measureLabel("shuffle", secondarySize), scale: pixelScale)
        let queue = pixelCeil(measureLabel("add to queue", secondarySize), scale: pixelScale)
        let itemCount: CGFloat = hasPlaylistActions ? 4 : 3
        return play + shuffle + queue + (hasPlaylistActions ? playlistBox : 0)
            + (itemCount - 1) * AlbumDetailActionLayout.actionSpacing
    }

    static func headerPlan(
        title: String,
        artist: String,
        hasPlaylistActions: Bool = true,
        windowSize: CGSize,
        pixelScale: CGFloat = NSScreen.main?.backingScaleFactor ?? 2,
        measureTitle: (String, CGFloat, Bool) -> CGFloat,
        measureUI: (String, CGFloat) -> CGFloat
    ) -> AlbumHeaderPlan {
        let compact = isCompact(windowSize: windowSize)
        let backBottom = backBottom(windowSize: windowSize)
        let budget = availableHeaderBudget(windowSize: windowSize)
        let cover = coverSize(windowSize: windowSize)
        let columnGap = compact ? compactColumnGap : wideColumnGap
        let width = max(100, windowSize.width - ResonantWindowTokens.gutter(windowWidth: windowSize.width) * 2
            - cover - columnGap)
        let actionHeight = AlbumDetailActionLayout.buttonSize(windowSize: windowSize)
        let actionsWidth = actionRowWidth(
            windowSize: windowSize, hasPlaylistActions: hasPlaylistActions, pixelScale: pixelScale)
        let split = HomeTitleFitter.split(title)
        let isCJK = HomeTitleFitter.containsCJK(split.main)
        let mainTitle = isCJK ? split.main : split.main.lowercased()
        let edition = split.edition
        let editionDisplay = edition.map { isCJK ? $0 : $0.lowercased() }
        let candidates = HomeTitleFitter.breakCandidates(in: mainTitle, isCJK: isCJK)
        let compactEditionFontSize: CGFloat = 20
        let compactEditionLineHeight: CGFloat = 24
        let compactEditionTopGap: CGFloat = 8
        let editionFontSize: CGFloat = compact ? compactEditionFontSize : 24
        let editionLineHeight: CGFloat = compact ? compactEditionLineHeight : 32
        let editionTopGap: CGFloat = compact ? compactEditionTopGap : 12

        func lineHeight(for size: CGFloat) -> CGFloat {
            (size * (isCJK ? 1.08 : 0.905)).rounded()
        }

        func makeLayout(
            lines: [String], size: CGFloat, layoutEdition: String?, truncated: Bool
        ) -> HomeTitleLayout {
            HomeTitleLayout(
                lines: lines, edition: layoutEdition, fontSize: size,
                lineHeight: lineHeight(for: size), isCJK: isCJK,
                isTruncated: truncated,
                usesLightWeight: AlbumDetailLayout.usesLightTitleWeight(size: size, isCJK: isCJK, compact: compact))
        }

        func inlineEditionFits() -> Bool {
            guard let editionDisplay else { return false }
            let editionWidth = measureUI(editionDisplay, compactEditionFontSize)
            let artistWidth = min(measureUI(artist, 24), 200)
            return artistWidth + 32 + editionWidth + 32 + actionsWidth <= width
        }

        func standaloneEditionFitsWidth() -> Bool {
            guard let editionDisplay else { return false }
            return measureUI(editionDisplay, editionFontSize) <= width
        }

        func noEditionTwoLine(
            placement: AlbumEditionPlacement,
            combinedBottom: Bool = true
        ) -> AlbumHeaderPlan {
            let baseTwo: CGFloat = isCJK ? 56 : 64
            let floorTitleHeight = max(0, budget - titleActionGap - actionHeight)
            let sizes = Array(stride(from: baseTwo, through: 20, by: -4))
            for size in sizes {
                let lh = lineHeight(for: size)
                guard CGFloat(2) * lh <= floorTitleHeight else { continue }
                if let lines = HomeTitleFitter.bestLines(
                    mainTitle, count: 2, candidates: candidates,
                    size: size, isCJK: isCJK, maxWidth: width, measure: measureTitle) {
                    return makePlan(
                        layout: makeLayout(lines: lines, size: size, layoutEdition: nil, truncated: false),
                        placement: placement, inlineEdition: nil,
                        showsMetadata: false, combinesArtistAndActions: combinedBottom,
                        metadataBottomPadding: 0, headerContentHeight: CGFloat(2) * lh)
                }
            }
            let fallbackSize: CGFloat = sizes.last ?? 24
            let lh = lineHeight(for: fallbackSize)
            let maxLines = max(1, min(2, Int((floorTitleHeight / lh).rounded(.down))))
            let truncated = HomeTitleFitter.truncate(
                mainTitle, maxLines: maxLines, size: fallbackSize, isCJK: isCJK,
                maxWidth: width, measure: measureTitle)
            let shownLines = truncated.lines.isEmpty ? [String(mainTitle.prefix(1))] : truncated.lines
            return makePlan(
                layout: makeLayout(
                    lines: shownLines, size: fallbackSize, layoutEdition: nil,
                    truncated: true),
                placement: placement, inlineEdition: nil,
                showsMetadata: false, combinesArtistAndActions: combinedBottom,
                metadataBottomPadding: 0,
                headerContentHeight: CGFloat(shownLines.count) * lh)
        }

        func singleLineNoEdition(placement: AlbumEditionPlacement) -> AlbumHeaderPlan {
            let baseSingle: CGFloat = isCJK ? 56 : 64
            let baseLayoutSize = baseSingle
            let stackedStatsHeight = lineHeight(for: baseLayoutSize) + 12 + 28 + 8 + actionHeight
            if stackedStatsHeight <= budget {
                let size = baseLayoutSize
                let lines = HomeTitleFitter.bestLines(
                    mainTitle, count: 1, candidates: candidates,
                    size: size, isCJK: isCJK, maxWidth: width, measure: measureTitle)
                    ?? [mainTitle]
                return makePlan(
                    layout: makeLayout(lines: lines, size: size, layoutEdition: nil, truncated: lines.isEmpty),
                    placement: placement, inlineEdition: nil,
                    showsMetadata: true, combinesArtistAndActions: false,
                    metadataBottomPadding: 8, headerContentHeight: lineHeight(for: size))
            }
            let floorTitleHeight = max(0, budget - titleActionGap - actionHeight)
            var fittedSize = baseLayoutSize
            while fittedSize > 20, lineHeight(for: fittedSize) > floorTitleHeight {
                fittedSize -= 4
            }
            let lines = HomeTitleFitter.bestLines(
                mainTitle, count: 1, candidates: candidates,
                size: fittedSize, isCJK: isCJK, maxWidth: width, measure: measureTitle)
                ?? HomeTitleFitter.truncate(
                    mainTitle, maxLines: 1, size: fittedSize, isCJK: isCJK,
                    maxWidth: width, measure: measureTitle).lines
            return makePlan(
                layout: makeLayout(
                    lines: lines.isEmpty ? [mainTitle] : lines,
                    size: fittedSize, layoutEdition: nil,
                    truncated: lines.isEmpty),
                placement: placement, inlineEdition: nil,
                showsMetadata: false, combinesArtistAndActions: true,
                metadataBottomPadding: 0, headerContentHeight: lineHeight(for: fittedSize))
        }

        func makePlan(
            layout: HomeTitleLayout,
            placement: AlbumEditionPlacement,
            inlineEdition: String?,
            showsMetadata: Bool,
            combinesArtistAndActions: Bool,
            metadataBottomPadding: CGFloat,
            headerContentHeight: CGFloat
        ) -> AlbumHeaderPlan {
            let innerHeaderHeight = compact ? budget : max(cover, headerContentHeight)
            return AlbumHeaderPlan(
                windowSize: windowSize,
                isCompact: compact,
                backBottom: backBottom,
                budget: budget,
                coverSize: cover,
                headerHeight: innerHeaderHeight,
                columnGap: columnGap,
                titleWidth: width,
                rightColumnX: ResonantWindowTokens.gutter(windowWidth: windowSize.width) + cover + columnGap,
                actionRowWidth: actionsWidth,
                titleLayout: layout,
                editionPlacement: placement,
                inlineEdition: inlineEdition,
                fullEdition: split.edition,
                accessibilityTitle: title,
                showsMetadata: showsMetadata,
                combinesArtistAndActions: combinesArtistAndActions,
                metadataBottomPadding: metadataBottomPadding,
                editionTopGap: editionTopGap,
                editionFontSize: editionFontSize,
                editionLineHeight: editionLineHeight)
        }

        if !compact {
            let layout = HomeTitleFitter.fitDetail(
                title: mainTitle, edition: edition, maxWidth: width, compact: false,
                measure: measureTitle)
            let titleBlock = CGFloat(layout.lines.count) * layout.lineHeight
                + (layout.edition != nil ? editionTopGap + editionLineHeight : 0)
            let spacing: CGFloat = layout.edition != nil ? 8 : 12
            let contentHeight = titleBlock + spacing + 28 + 16 + actionHeight
            return makePlan(
                layout: layout,
                placement: edition != nil ? .standalone : .omitted,
                inlineEdition: nil, showsMetadata: true, combinesArtistAndActions: false,
                metadataBottomPadding: 16, headerContentHeight: contentHeight)
        }

        let baseSingle: CGFloat = isCJK ? 56 : 64
        let fitsSingleAtBase = HomeTitleFitter.bestLines(
            mainTitle, count: 1, candidates: candidates,
            size: baseSingle, isCJK: isCJK, maxWidth: width, measure: measureTitle) != nil

        if fitsSingleAtBase {
            let baseLines = HomeTitleFitter.bestLines(
                mainTitle, count: 1, candidates: candidates,
                size: baseSingle, isCJK: isCJK, maxWidth: width, measure: measureTitle) ?? [mainTitle]
            let baseLH = lineHeight(for: baseSingle)
            if edition != nil {
                let withStats = baseLH + (compactEditionTopGap + compactEditionLineHeight)
                    + 12 + 28 + 8 + actionHeight
                if withStats <= budget, standaloneEditionFitsWidth(), let editionDisplay {
                    let layout = makeLayout(
                        lines: baseLines, size: baseSingle, layoutEdition: editionDisplay, truncated: false)
                    return makePlan(
                        layout: layout, placement: .standalone, inlineEdition: nil,
                        showsMetadata: true, combinesArtistAndActions: false,
                        metadataBottomPadding: 8,
                        headerContentHeight: baseLH + 32 + 12 + 28 + 8 + actionHeight)
                }
                let sideBySide = baseLH + (compactEditionTopGap + compactEditionLineHeight)
                    + 12 + actionHeight
                if sideBySide <= budget, standaloneEditionFitsWidth(), let editionDisplay {
                    let layout = makeLayout(
                        lines: baseLines, size: baseSingle, layoutEdition: editionDisplay, truncated: false)
                    return makePlan(
                        layout: layout, placement: .standalone, inlineEdition: nil,
                        showsMetadata: false, combinesArtistAndActions: true,
                        metadataBottomPadding: 0,
                        headerContentHeight: baseLH + 32 + 12 + actionHeight)
                }
                return singleLineNoEdition(placement: .omitted)
            }
            return singleLineNoEdition(placement: .omitted)
        }

        // Two-line compact title paths.
        if let edition, editionDisplay != nil {
            let withEditionSize: CGFloat = isCJK ? 40 : 48
            let withEditionLH = lineHeight(for: withEditionSize)
            let blockHeight = withEditionLH * 2
            if budget >= 168 {
                let standaloneHeight = blockHeight + compactEditionTopGap + compactEditionLineHeight
                    + titleActionGap + actionHeight
                if standaloneHeight <= budget, standaloneEditionFitsWidth() {
                    let layout = makeLayout(
                        lines: HomeTitleFitter.bestLines(
                            mainTitle, count: 2, candidates: candidates,
                            size: withEditionSize, isCJK: isCJK, maxWidth: width, measure: measureTitle)
                            ?? HomeTitleFitter.truncate(
                                mainTitle, maxLines: 2, size: withEditionSize,
                                isCJK: isCJK, maxWidth: width, measure: measureTitle).lines,
                        size: withEditionSize, layoutEdition: editionDisplay, truncated: false)
                    return makePlan(
                        layout: layout, placement: .standalone, inlineEdition: nil,
                        showsMetadata: false, combinesArtistAndActions: true,
                        metadataBottomPadding: 0, headerContentHeight: standaloneHeight)
                }
                return noEditionTwoLine(placement: .omitted)
            }
            let inlineHeight = blockHeight + titleActionGap + actionHeight
            if let lines = HomeTitleFitter.bestLines(
                mainTitle, count: 2, candidates: candidates,
                size: withEditionSize, isCJK: isCJK, maxWidth: width, measure: measureTitle),
               inlineHeight <= budget, inlineEditionFits(), let editionDisplay {
                let layout = makeLayout(
                    lines: lines, size: withEditionSize, layoutEdition: nil, truncated: false)
                return makePlan(
                    layout: layout, placement: .inline, inlineEdition: editionDisplay,
                    showsMetadata: false, combinesArtistAndActions: true,
                    metadataBottomPadding: 0, headerContentHeight: inlineHeight)
            }
            return noEditionTwoLine(placement: .omitted)
        }

        return noEditionTwoLine(placement: .omitted)
    }
}
