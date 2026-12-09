import SwiftUI
import XCTest
@testable import RebornZuneCore

final class ResonantTypographyTests: XCTestCase {
    func testDocumentedTypeScaleMatchesDesignSystem() {
        let expected: [(ResonantTextStyle, CGFloat, Font.Weight, CGFloat, Double)] = [
            (.display1, 128, .ultraLight, 0.86, -0.035),
            (.display2, 96, .ultraLight, 0.88, -0.03),
            (.display3, 72, .light, 0.90, -0.025),
            (.display4, 48, .light, 0.95, -0.02),
            (.display5, 32, .light, 1.0, -0.015),
            (.title1, 24, .regular, 1.1, -0.005),
            (.title2, 20, .regular, 1.15, 0),
            (.title3, 17, .medium, 1.2, 0.005),
            (.labelL, 12, .medium, 1.33, 0.14),
            (.labelM, 11, .medium, 1.45, 0.16),
            (.labelS, 10, .medium, 1.6, 0.18),
            (.numeric, 12, .regular, 1.33, 0.02),
            (.body, 13, .regular, 1.54, 0),
            (.bodyL, 15, .regular, 1.47, 0),
        ]
        XCTAssertEqual(ResonantTextStyle.allCases.count, 14)
        for (style, size, weight, lineHeight, tracking) in expected {
            XCTAssertEqual(style.size, size, "\(style)")
            XCTAssertEqual(style.weight, weight, "\(style)")
            XCTAssertEqual(style.lineHeight, lineHeight, accuracy: 0.000_001, "\(style)")
            XCTAssertEqual(style.trackingEm, tracking, accuracy: 0.000_001, "\(style)")
            XCTAssertGreaterThanOrEqual(style.size, 10, "\(style)")
        }
    }

    func testLabelsAndNumericsUseTabularNumerals() {
        XCTAssertTrue(ResonantTextStyle.numeric.usesTabularNumerals)
        XCTAssertTrue(ResonantTextStyle.labelS.usesTabularNumerals)
        XCTAssertTrue(ResonantTextStyle.labelM.usesTabularNumerals)
        XCTAssertTrue(ResonantTextStyle.labelL.usesTabularNumerals)
        XCTAssertFalse(ResonantTextStyle.body.usesTabularNumerals)
        XCTAssertFalse(ResonantTextStyle.display1.usesTabularNumerals)
    }

    func testTrackingIsConvertedFromEmToPoints() {
        XCTAssertEqual(ResonantTextStyle.labelM.trackingPoints(for: "ARTIST"), 1.76, accuracy: 0.000_001)
        XCTAssertEqual(ResonantTextStyle.display2.trackingPoints(for: "albums"), -2.88, accuracy: 0.000_001)
        XCTAssertEqual(ResonantTextStyle.numeric.trackingPoints(for: "03:42"), 0.24, accuracy: 0.000_001)
    }

    func testCJKDisablesCaseTransformsAndTracking() {
        XCTAssertEqual(ResonantTextStyle.labelM.transformedText("夜の音楽"), "夜の音楽")
        XCTAssertEqual(ResonantTextStyle.labelM.transformedText("artist"), "ARTIST")
        XCTAssertEqual(ResonantTextStyle.display2.transformedText("專輯"), "專輯")
        XCTAssertEqual(ResonantTextStyle.display2.transformedText("albums"), "albums")
        XCTAssertEqual(ResonantTextStyle.labelM.trackingPoints(for: "夜の音楽"), 0)
        XCTAssertEqual(ResonantTextStyle.display2.trackingPoints(for: "專輯"), 0)
        XCTAssertEqual(ResonantTextStyle.labelM.resolvedWeight(for: "音楽"), .medium)
    }

    func testCJKDisplayWeightHasLightMinimum() {
        XCTAssertEqual(ResonantTextStyle.display1.resolvedWeight(for: "音楽"), .light)
        XCTAssertEqual(ResonantTextStyle.display2.resolvedWeight(for: "앨범"), .light)
        XCTAssertEqual(ResonantTextStyle.display3.resolvedWeight(for: "音乐"), .light)
        XCTAssertEqual(ResonantTextStyle.display1.resolvedWeight(for: "music"), .ultraLight)
        XCTAssertEqual(ResonantTextStyle.title1.resolvedWeight(for: "音乐"), .regular)
    }

    func testDisplayTokensUseWindowBreakpoints() {
        XCTAssertEqual(ResonantTextStyle.pageTitle(for: CGSize(width: 1440, height: 900)), .display1)
        XCTAssertEqual(ResonantTextStyle.pageTitle(for: CGSize(width: 1100, height: 900)), .display2)
        XCTAssertEqual(ResonantTextStyle.pageTitle(for: CGSize(width: 900, height: 600)), .display4)
        XCTAssertEqual(ResonantTextStyle.detailTitle(for: CGSize(width: 1440, height: 900)), .display2)
        XCTAssertEqual(ResonantTextStyle.detailTitle(for: CGSize(width: 900, height: 900)), .display4)
        XCTAssertEqual(ResonantTextStyle.sectionTitle(for: CGSize(width: 900, height: 600)), .display5)
    }

    func testMixedCJKAndLatinKeepsOriginalText() {
        let text = "Night 夜"
        XCTAssertEqual(ResonantTextStyle.labelS.transformedText(text), text)
        XCTAssertEqual(ResonantTextStyle.labelS.trackingPoints(for: text), 0)
    }
}
