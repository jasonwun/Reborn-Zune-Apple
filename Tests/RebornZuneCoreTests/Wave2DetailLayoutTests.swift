import SwiftUI
import XCTest
@testable import RebornZuneCore

final class Wave2DetailLayoutTests: XCTestCase {
    func testCompactHeaderTokenAndCollapseThreshold() {
        XCTAssertEqual(ResonantDetailLayout.compactHeaderHeight, 56)
        XCTAssertFalse(ResonantDetailLayout.isHeaderCollapsed(headerBottom: 1))
        XCTAssertTrue(ResonantDetailLayout.isHeaderCollapsed(headerBottom: 0))
        XCTAssertTrue(ResonantDetailLayout.isHeaderCollapsed(headerBottom: -40))
    }

    func testMinimumWindowTrackViewportFitsSevenRowsAfterCollapse() {
        let viewportHeight: CGFloat = 448
        XCTAssertEqual(ResonantDetailLayout.fullyVisibleTrackRows(
            viewportHeight: viewportHeight, compactHeaderVisible: true), 7)
    }

    func testResponsiveDisplayTitlesUseTokenStepsAndCJKRules() {
        XCTAssertEqual(ResonantTextStyle.pageTitle(for: CGSize(width: 1280, height: 800)), .display1)
        XCTAssertEqual(ResonantTextStyle.pageTitle(for: CGSize(width: 1279, height: 800)), .display2)
        XCTAssertEqual(ResonantTextStyle.pageTitle(for: CGSize(width: 1000, height: 800)), .display2)
        XCTAssertEqual(ResonantTextStyle.pageTitle(for: CGSize(width: 999, height: 800)), .display3)
        XCTAssertEqual(ResonantTextStyle.pageTitle(for: CGSize(width: 1440, height: 719)), .display2)

        let style = ResonantTextStyle.display1
        XCTAssertEqual(style.transformedText("夜间 Drive"), "夜间 Drive")
        XCTAssertEqual(style.trackingPoints(for: "夜间 Drive"), 0)
        XCTAssertEqual(style.resolvedWeight(for: "夜间 Drive"), .light)
        XCTAssertEqual(style.size, 128)
    }
}
