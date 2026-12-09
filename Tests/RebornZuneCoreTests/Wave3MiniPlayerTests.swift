import XCTest
@testable import RebornZuneCore

@MainActor
final class Wave3MiniPlayerTests: XCTestCase {
    func testNextPreviewIsPinnedOnlyAtWideBreakpoint() {
        XCTAssertEqual(MiniPlayerLayout.nextPreviewMinimumWindowWidth, 1100)
        XCTAssertTrue(MiniPlayerLayout.showsNextPreview(windowWidth: 1440, hasNextTrack: true))
        XCTAssertTrue(MiniPlayerLayout.showsNextPreview(windowWidth: 1100, hasNextTrack: true))
        XCTAssertFalse(MiniPlayerLayout.showsNextPreview(windowWidth: 1099, hasNextTrack: true))
        XCTAssertFalse(MiniPlayerLayout.showsNextPreview(windowWidth: 1000, hasNextTrack: true))
        XCTAssertFalse(MiniPlayerLayout.showsNextPreview(windowWidth: 900, hasNextTrack: true))
    }

    func testNextPreviewDoesNotReserveSpaceWithoutANextTrack() {
        XCTAssertFalse(MiniPlayerLayout.showsNextPreview(windowWidth: 1440, hasNextTrack: false))
        XCTAssertFalse(MiniPlayerLayout.showsNextPreview(windowWidth: 1100, hasNextTrack: false))
    }
}
