import XCTest
@testable import RebornZuneCore

final class Wave3NowPlayingTests: XCTestCase {
    func testBackControlUsesTrafficLightSafeGeometry() {
        XCTAssertEqual(ResonantWindowTokens.trafficLightClearX, 96)
        XCTAssertEqual(ResonantWindowTokens.nowPlayingBackButtonSize, 36)
        XCTAssertEqual(NowPlayingLayout.backButtonBorderWidth, 1)
        XCTAssertEqual(NowPlayingLayout.escapeKeycapBorderWidth, 1)
        XCTAssertEqual(NowPlayingLayout.escapeKeycapCornerRadius, 0)
        XCTAssertEqual(ResonantButtonStyle.focusRingWidth, 2)
        XCTAssertEqual(ResonantButtonStyle.focusRingOffset, 2)
    }

    func testUpNextRailAndCoverGeometryMatchDesignTokens() {
        XCTAssertEqual(ResonantWindowTokens.upNextRailWidth, 320)
        XCTAssertEqual(ResonantWindowTokens.upNextRailTop, 72)
        XCTAssertEqual(ResonantWindowTokens.upNextRailBottom, 22)
        XCTAssertEqual(ResonantWindowTokens.wideGutter, 56)
        XCTAssertEqual(ResonantWindowTokens.upNextRailContentGap, 32)
        XCTAssertEqual(NowPlayingLayout.contentTrailingInset(showsRail: true), 352)
        XCTAssertEqual(NowPlayingLayout.contentTrailingInset(showsRail: false), 0)
        XCTAssertEqual(NowPlayingLayout.coverArtSize(windowWidth: 1440), 160)
        XCTAssertEqual(NowPlayingLayout.coverArtSize(windowWidth: 1080), 112)
    }

    func testNowPlayingUsesFinalScrims() throws {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let screenSource = try String(
            contentsOf: repositoryRoot.appending(path: "Sources/RebornZuneCore/Views/Resonant/Screens/NowPlayingScreen.swift"),
            encoding: .utf8
        )
        let colorsSource = try String(
            contentsOf: repositoryRoot.appending(path: "Sources/RebornZuneCore/Design/ResonantColors.swift"),
            encoding: .utf8
        )

        XCTAssertFalse(screenSource.contains("scrimArtDim"))
        XCTAssertFalse(colorsSource.contains("artDim"))
        XCTAssertTrue(screenSource.contains("ResonantColors.scrimArtTop"))
        XCTAssertTrue(screenSource.contains("ResonantColors.scrimArtBottom"))
        XCTAssertTrue(colorsSource.contains("RadialGradient("))
        XCTAssertTrue(colorsSource.contains("center: .topLeading"))
        XCTAssertTrue(colorsSource.contains("endRadius: radii.width"))
    }

    func testNowPlayingContainsNoFakeFavoriteStateOrHeartControl() throws {
        let testFile = URL(fileURLWithPath: #filePath)
        let repositoryRoot = testFile
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let sourceURL = repositoryRoot.appending(path: "Sources/RebornZuneCore/Views/Resonant/Screens/NowPlayingScreen.swift")
        let source = try String(contentsOf: sourceURL, encoding: .utf8)

        XCTAssertFalse(source.contains("@State private var liked"))
        XCTAssertFalse(source.contains("likeButton"))
        XCTAssertFalse(source.contains("heart.fill"))
        XCTAssertFalse(source.contains("\"heart\""))
    }
}
