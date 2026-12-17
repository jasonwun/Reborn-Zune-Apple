import AppKit
import SwiftUI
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

    func testRenderedPlayDiscUsesDesignVerticalCenter() throws {
        for width in [900.0, 1100.0, 1440.0] as [CGFloat] {
            let image = try renderMiniPlayer(width: width)
            let discRows = try pixelRows(
                image: image, x: Int(width / 2), yRange: 0..<72,
                red: 0xFF, green: 0x00, blue: 0x80)

            XCTAssertEqual(midpoint(discRows), 46, accuracy: 0.75, "Play disc center at width \(width)")
            let discDiameter = discRows.isEmpty ? 0 : CGFloat(discRows.last! - discRows.first! + 1)
            XCTAssertEqual(discDiameter, 36, accuracy: 1, "Play disc diameter at width \(width)")
        }
    }

    func testScrubberInputViewFillsTwentyEightPointsAtTopOfMiniPlayer() throws {
        let cases: [(width: CGFloat, trackX: CGFloat, trackWidth: CGFloat)] = [
            (900, 352, 196), (1100, 388, 324), (1440, 558, 324)
        ]
        for item in cases {
            let engine = PlaybackEngine()
            engine.setQueue([Music(
                id: "input", url: URL(fileURLWithPath: "/tmp/input.m4a"),
                title: "Track", artist: "Artist", albumArtist: "Artist", albumTitle: "Album",
                year: nil, duration: 252, artworkData: nil)])
            let controller = NSHostingController(rootView:
                MiniPlayer(engine: engine, spacing: ResonantSpacing.for(.cozy), onOpenNowPlaying: {})
                    .environment(\.resonantWindowSize, CGSize(width: item.width, height: 900))
                    .frame(width: item.width, height: MiniPlayerLayout.height)
            )
            let window = NSWindow(
                contentRect: CGRect(x: 0, y: 0, width: item.width, height: MiniPlayerLayout.height),
                styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentViewController = controller
            controller.view.frame = CGRect(x: 0, y: 0, width: item.width, height: MiniPlayerLayout.height)
            window.orderFrontRegardless()
            controller.view.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date())

            let input = try XCTUnwrap(findScrubberInput(in: controller.view))
            let frame = input.convert(input.bounds, to: nil)
            XCTAssertEqual(frame.minX, item.trackX, "Track x at width \(item.width)")
            XCTAssertEqual(frame.width, item.trackWidth, "Track width at width \(item.width)")
            XCTAssertEqual(MiniPlayerLayout.height - frame.maxY, 0, "Input top at width \(item.width)")
            XCTAssertEqual(frame.height, 28, "Input height at width \(item.width)")
            window.orderOut(nil)
        }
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

    private func renderMiniPlayer(width: CGFloat) throws -> CGImage {
        let engine = PlaybackEngine()
        engine.setQueue([Music(
            id: "render", url: URL(fileURLWithPath: "/tmp/render.m4a"),
            title: "Track", artist: "Artist", albumArtist: "Artist", albumTitle: "Album",
            year: nil, duration: 252, artworkData: nil)])
        let renderer = ImageRenderer(content:
            MiniPlayer(engine: engine, spacing: ResonantSpacing.for(.cozy), onOpenNowPlaying: {})
                .environment(\.resonantWindowSize, CGSize(width: width, height: 900))
                .environment(\.resonantLayout, ResonantLayout.mac(screen: CGSize(width: 1512, height: 949)))
                .frame(width: width, height: MiniPlayerLayout.height)
        )
        renderer.scale = 1
        return try XCTUnwrap(renderer.cgImage)
    }

    private func pixelRows(
        image: CGImage, x: Int, yRange: Range<Int>,
        red: UInt8, green: UInt8, blue: UInt8
    ) throws -> [Int] {
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try XCTUnwrap(CGContext(
            data: &pixels, width: image.width, height: image.height,
            bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return yRange.filter { y in
            let offset = (y * image.width + x) * 4
            return abs(Int(pixels[offset]) - Int(red)) <= 2 &&
                abs(Int(pixels[offset + 1]) - Int(green)) <= 2 &&
                abs(Int(pixels[offset + 2]) - Int(blue)) <= 2
        }
    }

    private func midpoint(_ rows: [Int]) -> CGFloat {
        guard let first = rows.first, let last = rows.last else { return -1 }
        return CGFloat(first + last) / 2
    }

    private func findScrubberInput(in view: NSView) -> NSView? {
        if view.accessibilityIdentifier() == "playback-scrubber-input" { return view }
        for subview in view.subviews {
            if let match = findScrubberInput(in: subview) { return match }
        }
        return nil
    }
}
