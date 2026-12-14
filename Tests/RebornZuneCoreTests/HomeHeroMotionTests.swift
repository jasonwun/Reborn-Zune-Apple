import CoreGraphics
import XCTest
@testable import RebornZuneCore

final class HomeHeroMotionTests: XCTestCase {
    func testReduceMotionUsesOnlyAnEightyMillisecondCrossFade() {
        XCTAssertEqual(HomeHeroMotion.duration(reduceMotion: true), 0.08)
        XCTAssertEqual(HomeHeroMotion.duration(reduceMotion: false), 0.9)

        for layer in [HomeHeroMotion.Layer.background, .title, .cover, .details] {
            XCTAssertEqual(HomeHeroMotion.offset(
                layer: layer, relativePosition: 0.5, panelWidth: 1267,
                titleWidth: 600, rowIndex: 2, reduceMotion: true), 0)
        }
        XCTAssertEqual(HomeHeroMotion.opacity(
            layer: .title, relativePosition: 0.5, rowIndex: 0, reduceMotion: true), 0.5)
    }

    func testLayeredMotionMatchesPrototypeDistancesAndStagger() {
        XCTAssertEqual(HomeHeroMotion.offset(
            layer: .background, relativePosition: 0.5, panelWidth: 1267,
            titleWidth: 600, rowIndex: 0, reduceMotion: false), 100)
        XCTAssertEqual(HomeHeroMotion.offset(
            layer: .cover, relativePosition: 0.5, panelWidth: 1267,
            titleWidth: 600, rowIndex: 0, reduceMotion: false), 633.5)
        XCTAssertEqual(HomeHeroMotion.offset(
            layer: .details, relativePosition: 1, panelWidth: 1267,
            titleWidth: 600, rowIndex: 2, reduceMotion: false), 1413)
        XCTAssertEqual(HomeHeroMotion.opacity(
            layer: .title, relativePosition: 0.5, rowIndex: 0, reduceMotion: false), 0.775)
        XCTAssertEqual(HomeHeroMotion.opacity(
            layer: .details, relativePosition: 0.5, rowIndex: 0, reduceMotion: false), 0.3,
            accuracy: 0.000_001)
    }
}
