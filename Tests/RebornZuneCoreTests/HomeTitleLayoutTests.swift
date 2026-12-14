import CoreGraphics
import XCTest
@testable import RebornZuneCore

final class HomeTitleLayoutTests: XCTestCase {
    private let latinMeasure: (String, CGFloat, Bool) -> CGFloat = { text, size, _ in
        CGFloat(text.count) * size * 0.32
    }
    private let squareMeasure: (String, CGFloat, Bool) -> CGFloat = { text, size, _ in
        CGFloat(text.count) * size
    }

    func testWindowMetricsMatchWideAndCompactArtboards() {
        let wide = HomeHeroMetrics(windowSize: CGSize(width: 1440, height: 900))
        XCTAssertEqual(wide.gutter, 56)
        XCTAssertEqual(wide.panelWidth, 1267)
        XCTAssertEqual(wide.titleTop, 156)
        XCTAssertEqual(wide.coverSize, 288)
        XCTAssertEqual(wide.coverTop, 484)
        XCTAssertEqual(wide.trackLimit, 6)
        XCTAssertEqual(wide.latinSteps, [168, 132, 104, 80])
        XCTAssertEqual(wide.cjkSteps, [144, 112, 88, 68])

        let compact = HomeHeroMetrics(windowSize: CGSize(width: 900, height: 600))
        XCTAssertEqual(compact.gutter, 32)
        XCTAssertEqual(compact.panelWidth, 796)
        XCTAssertEqual(compact.titleTop, 104)
        XCTAssertEqual(compact.coverSize, 184)
        XCTAssertEqual(compact.coverTop, 300)
        XCTAssertEqual(compact.trackLimit, 3)
        XCTAssertEqual(compact.latinSteps, [104, 84, 64, 48])
        XCTAssertEqual(compact.cjkSteps, [88, 72, 56, 40])
    }

    func testTitleTopUsesWidthAndHeightRules() {
        XCTAssertEqual(HomeHeroMetrics(windowSize: CGSize(width: 900, height: 900)).titleTop, 104)
        XCTAssertEqual(HomeHeroMetrics(windowSize: CGSize(width: 1120, height: 700)).titleTop, 124)
        XCTAssertEqual(HomeHeroMetrics(windowSize: CGSize(width: 1120, height: 800)).titleTop, 156)
        XCTAssertEqual(HomeHeroMetrics(windowSize: CGSize(width: 1440, height: 900)).titleTop, 156)
    }

    func testIntermediateHeightUsesCompactHeroButWidthBasedGutter() {
        let metrics = HomeHeroMetrics(windowSize: CGSize(width: 1120, height: 700))

        XCTAssertTrue(metrics.compact)
        XCTAssertEqual(metrics.gutter, 40)
        XCTAssertEqual(metrics.titleTop, 124)
        XCTAssertEqual(metrics.coverSize, 184)
        XCTAssertEqual(metrics.detailCoverSize, 144)
        XCTAssertEqual(metrics.coverTop, 400)
        XCTAssertEqual(metrics.latinSteps, [104, 84, 64, 48])
    }

    func testExtraLargeWindowKeepsWideHeroWithinAvailableHeight() {
        let metrics = HomeHeroMetrics(windowSize: CGSize(width: 1920, height: 1200))
        let split = HomeTitleFitter.split(
            "The Unbearable Lightness of Being Awake at 4 A.M. (Deluxe Edition) [2024 Remaster]")
        let fitted = HomeTitleFitter.fit(
            title: split.main.lowercased(), edition: split.edition,
            metrics: metrics, measure: latinMeasure)

        XCTAssertFalse(metrics.compact)
        XCTAssertEqual(metrics.gutter, 56)
        XCTAssertEqual(metrics.coverTop, 784)
        XCTAssertLessThanOrEqual(
            CGFloat(fitted.lines.count) * fitted.lineHeight + 44,
            metrics.titleAvailableHeight)
    }

    func testBracketedEditionsMoveToSubtitle() {
        let split = HomeTitleFitter.split(
            "The Unbearable Lightness of Being Awake at 4 A.M. (Deluxe Edition) [2024 Remaster]")
        XCTAssertEqual(split.main, "The Unbearable Lightness of Being Awake at 4 A.M.")
        XCTAssertEqual(split.edition, "Deluxe Edition · 2024 Remaster")
    }

    func testLongEnglishTitleUsesArtboardStepAndLines() {
        let title = HomeTitleFitter.split(
            "The Unbearable Lightness of Being Awake at 4 A.M. (Deluxe Edition) [2024 Remaster]")
        let fitted = HomeTitleFitter.fit(
            title: title.main.lowercased(), edition: title.edition,
            metrics: HomeHeroMetrics(windowSize: CGSize(width: 1440, height: 900)),
            measure: latinMeasure)

        XCTAssertEqual(fitted.fontSize, 132)
        XCTAssertEqual(fitted.lines, ["the unbearable lightness", "of being awake at 4 a.m."])
        XCTAssertFalse(fitted.isTruncated)
        XCTAssertEqual(fitted.lineHeight, 119, accuracy: 0.000_001)
    }

    func testLongCJKTitleUsesCompactArtboardStepWithoutOrphanCharacter() {
        let fitted = HomeTitleFitter.fit(
            title: "潮汐与灯塔之间的漫长夏天和海边来信", edition: nil,
            metrics: HomeHeroMetrics(windowSize: CGSize(width: 900, height: 600)),
            measure: squareMeasure)

        XCTAssertEqual(fitted.fontSize, 72)
        XCTAssertEqual(fitted.lines, ["潮汐与灯塔之间的", "漫长夏天和海边来信"])
        XCTAssertFalse(fitted.isTruncated)
        XCTAssertEqual(fitted.lineHeight, 78, accuracy: 0.000_001)
        XCTAssertFalse(fitted.lines.contains { $0.count == 1 })
    }

    func testSmallestStepTruncatesOnlyAsLastResortWithinThreeLines() {
        let fitted = HomeTitleFitter.fit(
            title: String(repeating: "潮", count: 80), edition: nil,
            metrics: HomeHeroMetrics(windowSize: CGSize(width: 900, height: 600)),
            measure: squareMeasure)

        XCTAssertEqual(fitted.fontSize, 40)
        XCTAssertEqual(fitted.lines.count, 3)
        XCTAssertTrue(fitted.isTruncated)
        XCTAssertTrue(fitted.lines.last?.hasSuffix("…") == true)
        for line in fitted.lines {
            XCTAssertLessThanOrEqual(squareMeasure(line, fitted.fontSize, true), 742)
        }
    }

    func testEnglishFallbackWrapsAtWordBoundariesAndPreservesSpacesOnLastLine() {
        let title = "what the lighthouse keeper wrote down on the backs of forty unsent postcards while he waited for the last boat to come around the point and carry every one of them home"
        let fitted = HomeTitleFitter.fit(
            title: title, edition: nil,
            metrics: HomeHeroMetrics(windowSize: CGSize(width: 900, height: 600)),
            measure: { text, _, _ in CGFloat(text.count) * 20 })
        let originalWords = Set(title.split(separator: " ").map(String.init))
        let lastLine = try! XCTUnwrap(fitted.lines.last)

        XCTAssertTrue(fitted.isTruncated)
        XCTAssertTrue(lastLine.hasSuffix("…"))
        XCTAssertTrue(lastLine.contains(" "))
        for word in lastLine.dropLast().split(separator: " ").map(String.init) {
            XCTAssertTrue(originalWords.contains(word), "Broken word before ellipsis: \(word)")
        }
    }

    func testSingleOversizedWordMayUseCharacterFallback() {
        let title = "Counterclockwisenesses"
        let fitted = HomeTitleFitter.fit(
            title: title, edition: nil,
            metrics: HomeHeroMetrics(windowSize: CGSize(width: 900, height: 600)),
            measure: squareMeasure)

        XCTAssertGreaterThan(fitted.lines.count, 1)
        XCTAssertEqual(fitted.lines.joined(), title)
    }

    func testFallbackLineCountRespectsRemainingHeightAndEdition() {
        let split = HomeTitleFitter.split(
            "What the Lighthouse Keeper Wrote Down on the Backs of Forty Unsent Postcards While He Waited for the Last Boat to Come Around the Point and Carry Every One of Them Home (Deluxe Edition)")
        let metrics = HomeHeroMetrics(windowSize: CGSize(width: 900, height: 600))
        let fitted = HomeTitleFitter.fit(
            title: split.main.lowercased(), edition: split.edition,
            metrics: metrics, measure: squareMeasure)

        XCTAssertLessThanOrEqual(
            CGFloat(fitted.lines.count) * fitted.lineHeight + 44,
            metrics.titleAvailableHeight)
    }

    @MainActor
    func testBundledFontMeasurementsKeepPrototypeStressTitlesInsideTheirColumns() {
        let wide = HomeHeroMetrics(windowSize: CGSize(width: 1440, height: 900))
        let english = HomeTitleFitter.split(
            "The Unbearable Lightness of Being Awake at 4 A.M. (Deluxe Edition) [2024 Remaster]")
        let fittedEnglish = HomeTitleFitter.fit(
            title: english.main.lowercased(), edition: english.edition, metrics: wide,
            measure: { text, size, cjk in
                HomeTitleTypography.width(
                    text, size: size, isCJK: cjk, light: cjk || size <= 104)
            })
        XCTAssertEqual(fittedEnglish.fontSize, 132)
        for line in fittedEnglish.lines {
            XCTAssertLessThanOrEqual(HomeTitleTypography.width(
                line, size: fittedEnglish.fontSize, isCJK: false, light: false), wide.titleWidth)
        }

        let compact = HomeHeroMetrics(windowSize: CGSize(width: 900, height: 600))
        let fittedCJK = HomeTitleFitter.fit(
            title: "潮汐与灯塔之间的漫长夏天和海边来信", edition: nil, metrics: compact,
            measure: { HomeTitleTypography.width($0, size: $1, isCJK: $2, light: true) })
        XCTAssertEqual(fittedCJK.fontSize, 72)
        for line in fittedCJK.lines {
            XCTAssertLessThanOrEqual(HomeTitleTypography.width(
                line, size: fittedCJK.fontSize, isCJK: true, light: true), compact.titleWidth)
        }
    }

    func testCompactAlbumDetailWithEditionUsesHeightSafeSmallestStep() {
        let split = HomeTitleFitter.split(
            "The Unbearable Lightness of Being Awake at 4 A.M. (Deluxe Edition) [2024 Remaster]")
        let fitted = HomeTitleFitter.fitDetail(
            title: split.main.lowercased(), edition: split.edition,
            maxWidth: 668, compact: true, measure: latinMeasure)

        XCTAssertEqual(fitted.fontSize, 48)
        XCTAssertEqual(fitted.lines.count, 2)
        XCTAssertEqual(fitted.lineHeight, 43, accuracy: 0.000_001)
    }

    func testVeryLongCompactAlbumTitleStepsDownBeforeTruncating() {
        let fitted = HomeTitleFitter.fitDetail(
            title: "what the lighthouse keeper wrote down on the backs of forty unsent postcards while he waited for the last boat to come around the point and carry every one of them home",
            edition: nil, maxWidth: 668, compact: true, measure: latinMeasure)

        XCTAssertEqual(fitted.fontSize, 48)
        XCTAssertEqual(fitted.lines.count, 2)
        XCTAssertTrue(fitted.isTruncated)
    }

    func testHomeTrackRowsShowFiveThenMoreAtWideAndTwoThenMoreAtCompact() {
        let tracks = (1...10).map { "Track \($0)" }
        XCTAssertEqual(HomeTrackRows.rows(for: tracks, limit: 6).map(\.title),
                       ["Track 1", "Track 2", "Track 3", "Track 4", "Track 5", "5 more"])
        XCTAssertEqual(HomeTrackRows.rows(for: tracks, limit: 3).map(\.title),
                       ["Track 1", "Track 2", "8 more"])
        XCTAssertEqual(HomeTrackRows.rows(for: Array(tracks.prefix(3)), limit: 3).map(\.title),
                       ["Track 1", "Track 2", "Track 3"])
    }
}
