import AppKit
import XCTest
@testable import RebornZuneCore

@MainActor
final class Wave3MiniPlayerTests: XCTestCase {
    func testNextPreviewRequiresWideBreakpointAndActualSideColumnSpace() {
        XCTAssertEqual(MiniPlayerLayout.nextPreviewMinimumWindowWidth, 1100)
        XCTAssertTrue(MiniPlayerLayout.showsNextPreview(windowWidth: 1440, duration: 252, hasNextTrack: true))
        XCTAssertFalse(MiniPlayerLayout.showsNextPreview(windowWidth: 1100, duration: 252, hasNextTrack: true))
        XCTAssertFalse(MiniPlayerLayout.showsNextPreview(windowWidth: 1099, duration: 252, hasNextTrack: true))
        XCTAssertFalse(MiniPlayerLayout.showsNextPreview(windowWidth: 1000, duration: 252, hasNextTrack: true))
        XCTAssertFalse(MiniPlayerLayout.showsNextPreview(windowWidth: 900, duration: 252, hasNextTrack: true))
        XCTAssertFalse(MiniPlayerLayout.showsNextPreview(windowWidth: 1440, duration: 3_600, hasNextTrack: true))
    }

    func testNextPreviewDoesNotReserveSpaceWithoutANextTrack() {
        XCTAssertFalse(MiniPlayerLayout.showsNextPreview(windowWidth: 1440, duration: 252, hasNextTrack: false))
        XCTAssertFalse(MiniPlayerLayout.showsNextPreview(windowWidth: 1100, duration: 252, hasNextTrack: false))
    }

    func testComponentGeometryMatchesDesignTokens() {
        XCTAssertEqual(MiniPlayerLayout.height, 72)
        XCTAssertEqual(MiniPlayerLayout.artworkSize, 48)
        XCTAssertEqual(MiniPlayerLayout.playDiscSize, 36)
        XCTAssertEqual(MiniPlayerLayout.timeFontSize, 13)
        XCTAssertEqual(MiniPlayerLayout.minimumTimeColumnWidth, 34)
        XCTAssertEqual(MiniPlayerLayout.timeColumnWidth(duration: 252), 34)
        XCTAssertEqual(MiniPlayerLayout.timeColumnWidth(duration: 3_600), 56)
        XCTAssertEqual(MiniPlayerLayout.trackWidth(windowWidth: 1440), 324)
        XCTAssertEqual(MiniPlayerLayout.trackWidth(windowWidth: 1100), 324)
        XCTAssertEqual(MiniPlayerLayout.trackWidth(windowWidth: 1099), 196)
        XCTAssertEqual(MiniPlayerLayout.trackWidth(windowWidth: 900), 196)
        XCTAssertEqual(MiniPlayerLayout.restingScrubberHeight, 3)
        XCTAssertEqual(MiniPlayerLayout.activeScrubberHeight, 5)
        XCTAssertEqual(MiniPlayerLayout.scrubberThumbDiameter, 10)
        XCTAssertEqual(MiniPlayerLayout.scrubberHitTargetHeight, 28)
        XCTAssertEqual(MiniPlayerLayout.transportCenterY, 46)
        XCTAssertEqual(MiniPlayerLayout.horizontalPadding(windowWidth: 900), 32)
        XCTAssertEqual(MiniPlayerLayout.horizontalPadding(windowWidth: 1120), 40)
        XCTAssertEqual(MiniPlayerLayout.horizontalPadding(windowWidth: 1440), 56)
    }

    func testCenterColumnIsWindowCenteredAndLeavesSideContentClearance() {
        for width in [900.0, 1100.0, 1440.0] as [CGFloat] {
            let centerWidth = MiniPlayerLayout.centerColumnWidth(windowWidth: width, duration: 252)
            let centerFrame = MiniPlayerLayout.centerColumnFrame(windowWidth: width, duration: 252)
            let sideWidth = MiniPlayerLayout.sideColumnWidth(windowWidth: width, duration: 252, scale: 1)

            XCTAssertEqual(centerFrame.midX, width / 2)
            XCTAssertEqual(centerFrame.width, centerWidth)
            XCTAssertEqual(centerFrame.minY, 0)
            XCTAssertGreaterThanOrEqual(centerFrame.minX - MiniPlayerLayout.horizontalPadding(windowWidth: width) - sideWidth, 24)
            XCTAssertEqual(MiniPlayerLayout.transportFrame.midY, 46)
        }
        XCTAssertEqual(MiniPlayerLayout.sideColumnWidth(windowWidth: 900, duration: 252, scale: 1), 250)
        XCTAssertEqual(MiniPlayerLayout.sideColumnWidth(windowWidth: 1440, duration: 252, scale: 1), 432)
    }

    func testScrubberGeometryReadsFirstEventFrameAcrossResizeAndReattachment() {
        let geometry = MiniPlayerScrubberGeometry()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 600),
            styleMask: [.titled], backing: .buffered, defer: false)
        defer { window.orderOut(nil) }
        let scrubber = NSView(frame: NSRect(x: 352, y: 44, width: 196, height: 28))
        window.contentView?.addSubview(scrubber)

        XCTAssertTrue(geometry.frame.isNull)
        geometry.attach(to: scrubber)
        XCTAssertEqual(geometry.frame, CGRect(x: 352, y: 528, width: 196, height: 28))
        XCTAssertFalse(HomeControlLayout.isBottomControl(pointY: 527, scrubberFrame: geometry.frame))
        XCTAssertTrue(HomeControlLayout.isBottomControl(pointY: 528, scrubberFrame: geometry.frame))
        XCTAssertTrue(HomeControlLayout.isBottomControl(pointY: 529, scrubberFrame: geometry.frame))
        XCTAssertTrue(HomeControlLayout.isBottomControl(pointY: 555, scrubberFrame: geometry.frame))
        XCTAssertTrue(HomeControlLayout.isBottomControl(pointY: 556, scrubberFrame: geometry.frame))

        window.setContentSize(NSSize(width: 900, height: 739))
        XCTAssertEqual(geometry.frame, CGRect(x: 352, y: 667, width: 196, height: 28))
        XCTAssertFalse(HomeControlLayout.isBottomControl(pointY: 666, scrubberFrame: geometry.frame))
        XCTAssertTrue(HomeControlLayout.isBottomControl(pointY: 667, scrubberFrame: geometry.frame))
        XCTAssertTrue(HomeControlLayout.isBottomControl(pointY: 668, scrubberFrame: geometry.frame))

        geometry.detach(scrubber)
        XCTAssertTrue(geometry.frame.isNull)

        window.setContentSize(NSSize(width: 900, height: 600))
        let returningScrubber = NSView(frame: NSRect(x: 352, y: 44, width: 196, height: 28))
        window.contentView?.addSubview(returningScrubber)
        geometry.attach(to: returningScrubber)
        XCTAssertEqual(geometry.frame, CGRect(x: 352, y: 528, width: 196, height: 28))
        geometry.detach(returningScrubber)
    }
}
