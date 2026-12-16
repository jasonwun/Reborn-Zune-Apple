import XCTest
@testable import RebornZuneCore

final class ResonantDesignTokensTests: XCTestCase {
    func testDarkSemanticColorsMatchDesignTokens() {
        XCTAssertEqual(ResonantColorTokens.paper, ResonantColorValue(rgb: 0x0E0D0A))
        XCTAssertEqual(ResonantColorTokens.surfaceElevated, ResonantColorValue(rgb: 0x161512))
        XCTAssertEqual(ResonantColorTokens.surfaceHover, ResonantColorValue(rgb: 0x1F1D19))
        XCTAssertEqual(ResonantColorTokens.ink, ResonantColorValue(rgb: 0xF4F1EC))
        XCTAssertEqual(ResonantColorTokens.ink2, ResonantColorValue(rgb: 0x8A847B))
        XCTAssertEqual(ResonantColorTokens.ink3, ResonantColorValue(rgb: 0x736D64))
        XCTAssertEqual(ResonantColorTokens.ink4, ResonantColorValue(rgb: 0x2A2722))
        XCTAssertEqual(ResonantColorTokens.accent, ResonantColorValue(rgb: 0xFF0080))
        XCTAssertEqual(ResonantColorTokens.accentHover, ResonantColorValue(rgb: 0xFF2E96))
        XCTAssertEqual(ResonantColorTokens.accentPressed, ResonantColorValue(rgb: 0xD6006B))
        XCTAssertEqual(ResonantColorTokens.onAccent, ResonantColorTokens.paper)
        XCTAssertEqual(ResonantColorTokens.focusRing, ResonantColorTokens.ink)
        XCTAssertEqual(ResonantColorTokens.danger, ResonantColorTokens.accent)
    }

    func testArtAndScrimTokensMatchDesignTokens() {
        XCTAssertEqual(ResonantColorTokens.OnArt.v100, ResonantColorValue(rgb: 0xF4F1EC, opacity: 1))
        XCTAssertEqual(ResonantColorTokens.OnArt.v72, ResonantColorValue(rgb: 0xF4F1EC, opacity: 0.72))
        XCTAssertEqual(ResonantColorTokens.OnArt.v55, ResonantColorValue(rgb: 0xF4F1EC, opacity: 0.55))
        XCTAssertEqual(ResonantColorTokens.OnArt.v40, ResonantColorValue(rgb: 0xF4F1EC, opacity: 0.40))
        XCTAssertEqual(ResonantColorTokens.OnArt.v24, ResonantColorValue(rgb: 0xF4F1EC, opacity: 0.24))
        XCTAssertEqual(ResonantColorTokens.OnArt.v12, ResonantColorValue(rgb: 0xF4F1EC, opacity: 0.12))
        XCTAssertEqual(ResonantColorTokens.OnArt.v05, ResonantColorValue(rgb: 0xF4F1EC, opacity: 0.05))
        XCTAssertEqual(ResonantColorTokens.Scrim.modal, ResonantColorValue(rgb: 0x000000, opacity: 0.56))
        XCTAssertEqual(ResonantColorTokens.Scrim.panel, ResonantColorValue(rgb: 0x161512, opacity: 0.96))
        XCTAssertEqual(ResonantColorTokens.Scrim.artTop, ResonantColorValue(rgb: 0x0E0D0A, opacity: 0.72))
        XCTAssertEqual(ResonantColorTokens.Scrim.artTopRadii, CGSize(width: 480, height: 200))
        XCTAssertEqual(ResonantColorTokens.Scrim.artBottom, ResonantColorValue(rgb: 0x0E0D0A, opacity: 0.86))
    }
}
