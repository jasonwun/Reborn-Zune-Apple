import AppKit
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

    func testComponentGeometryMatchesDesignTokens() {
        XCTAssertEqual(MiniPlayerLayout.artworkSize, 48)
        XCTAssertEqual(MiniPlayerLayout.playDiscSize, 40)
        XCTAssertEqual(MiniPlayerLayout.restingScrubberHeight, 3)
        XCTAssertEqual(MiniPlayerLayout.horizontalPadding(windowWidth: 900), 32)
        XCTAssertEqual(MiniPlayerLayout.horizontalPadding(windowWidth: 1120), 40)
        XCTAssertEqual(MiniPlayerLayout.horizontalPadding(windowWidth: 1440), 56)
    }

    func testScrubberGeometryReadsFirstEventFrameAcrossResizeAndReattachment() {
        let geometry = MiniPlayerScrubberGeometry()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 600),
            styleMask: [.titled], backing: .buffered, defer: false)
        defer { window.orderOut(nil) }
        let scrubber = NSView(frame: NSRect(x: 0, y: 62, width: 900, height: 24))
        window.contentView?.addSubview(scrubber)

        XCTAssertTrue(geometry.frame.isNull)
        geometry.attach(to: scrubber)
        XCTAssertEqual(geometry.frame, CGRect(x: 0, y: 514, width: 900, height: 24))
        XCTAssertTrue(HomeControlLayout.isBottomControl(pointY: 514, scrubberFrame: geometry.frame))

        window.setContentSize(NSSize(width: 900, height: 739))
        XCTAssertEqual(geometry.frame, CGRect(x: 0, y: 653, width: 900, height: 24))
        XCTAssertFalse(HomeControlLayout.isBottomControl(pointY: 652, scrubberFrame: geometry.frame))
        XCTAssertTrue(HomeControlLayout.isBottomControl(pointY: 653, scrubberFrame: geometry.frame))
        XCTAssertTrue(HomeControlLayout.isBottomControl(pointY: 654, scrubberFrame: geometry.frame))

        geometry.detach(scrubber)
        XCTAssertTrue(geometry.frame.isNull)

        window.setContentSize(NSSize(width: 900, height: 600))
        let returningScrubber = NSView(frame: NSRect(x: 0, y: 62, width: 900, height: 24))
        window.contentView?.addSubview(returningScrubber)
        geometry.attach(to: returningScrubber)
        XCTAssertEqual(geometry.frame, CGRect(x: 0, y: 514, width: 900, height: 24))
        geometry.detach(returningScrubber)
    }
}
