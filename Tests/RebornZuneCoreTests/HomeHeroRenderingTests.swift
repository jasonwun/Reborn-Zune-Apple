import CoreGraphics
import SwiftUI
import XCTest
@testable import RebornZuneCore

@MainActor
final class HomeHeroRenderingTests: XCTestCase {
    func testWideFirstLineInkStartsAt156() throws {
        let metrics = HomeHeroMetrics(windowSize: CGSize(width: 1440, height: 900))
        let layout = HomeTitleLayout(
            lines: ["the unbearable lightness", "of being awake at 4 a.m."],
            edition: nil, fontSize: 132, lineHeight: 119,
            isCJK: false, isTruncated: false, usesLightWeight: false)
        let title = HomeHeroTitle(title: "Wide", layout: layout, metrics: metrics)
        let image = try render(title: title, originY: title.originY, metrics: metrics)

        XCTAssertEqual(try firstInkY(image), 156, accuracy: 1)
    }

    func testCompactFirstLineInkStartsAt104() throws {
        let metrics = HomeHeroMetrics(windowSize: CGSize(width: 900, height: 600))
        let layout = HomeTitleLayout(
            lines: ["low tide", "atlas"], edition: nil,
            fontSize: 84, lineHeight: 76,
            isCJK: false, isTruncated: false, usesLightWeight: false)
        let title = HomeHeroTitle(title: "Compact", layout: layout, metrics: metrics)
        let image = try render(title: title, originY: title.originY, metrics: metrics)

        XCTAssertEqual(try firstInkY(image), 104, accuracy: 1)
    }

    func testCompactTitleDescenderHasTwelvePointClearanceAboveActions() {
        let lineHeight: CGFloat = 58
        let lastLine = "down on the backs of forty"
        let spacing = HomeTitleTypography.actionRowSpacing(
            lastLine: lastLine, size: 64, lineHeight: lineHeight,
            isCJK: false, light: true, hasEdition: false)
        let inkBottom = lineHeight + HomeTitleTypography.inkBottom(
            lastLine, size: 64, lineHeight: lineHeight,
            isCJK: false, light: true)
        let buttonTop = lineHeight * 2 + spacing

        XCTAssertGreaterThanOrEqual(spacing, 12)
        XCTAssertGreaterThanOrEqual(buttonTop - inkBottom, 12)
    }

    func testWideTwoLineAlbumTitleWithEditionAlignsActionsToCoverBottom() {
        let metrics = HomeHeroMetrics(windowSize: CGSize(width: 1440, height: 900))
        let split = HomeTitleFitter.split(
            "The Unbearable Lightness of Being Awake at 4 A.M. (Deluxe Edition) [2024 Remaster]")
        let fitted = HomeTitleFitter.fitDetail(
            title: split.main.lowercased(), edition: split.edition,
            maxWidth: 1008, compact: false,
            measure: { HomeTitleTypography.width($0, size: $1, isCJK: $2, light: true) })
        let spacing = HomeTitleTypography.actionRowSpacing(
            lastLine: fitted.lines.last ?? split.main, size: fitted.fontSize,
            lineHeight: fitted.lineHeight, isCJK: fitted.isCJK,
            light: fitted.usesLightWeight, hasEdition: fitted.edition != nil)
        let titleHeight = CGFloat(fitted.lines.count) * fitted.lineHeight + 44
        let contentBottom = titleHeight + spacing + 28 + 16 + metrics.buttonHeight
        let actionBottom = max(metrics.detailCoverSize, contentBottom)

        XCTAssertEqual(fitted.lines.count, 2)
        XCTAssertEqual(fitted.fontSize, 80)
        XCTAssertEqual(spacing, 8)
        XCTAssertEqual(actionBottom, metrics.detailCoverSize)
    }

    func testBackgroundLayoutFootprintMatchesWindowInsteadOfOversizedArtwork() throws {
        let size = CGSize(width: 1120, height: 700)
        let album = Album(id: "background", title: "Background", albumArtist: "Artist", year: nil, tracks: [])
        let renderer = ImageRenderer(content:
            HomeHeroBackground(album: album, relativePosition: 0, reduceMotion: true, detail: false)
                .environment(\.resonantWindowSize, size)
        )
        renderer.scale = 1
        let image = try XCTUnwrap(renderer.cgImage)

        XCTAssertEqual(CGFloat(image.width), size.width)
        XCTAssertEqual(CGFloat(image.height), size.height)
    }

    func testPreviewHitRegionCoversExposedTitleAndCoverWithoutNavigationPagerOrPlayer() {
        let compact = HomeHeroMetrics(windowSize: CGSize(width: 900, height: 600))
        let compactRegion = { HomePreviewHitRegion.contains($0, metrics: compact) }
        XCTAssertTrue(compactRegion(CGPoint(x: 850, y: 104)))
        XCTAssertTrue(compactRegion(CGPoint(x: 850, y: 462)))
        XCTAssertTrue(compactRegion(CGPoint(x: 850, y: 425)))
        XCTAssertTrue(compactRegion(CGPoint(x: 850, y: 483)))
        XCTAssertFalse(compactRegion(CGPoint(x: 850, y: 484)))
        XCTAssertFalse(compactRegion(CGPoint(x: 850, y: 40)))
        XCTAssertFalse(compactRegion(CGPoint(x: 850, y: 510)))
        XCTAssertFalse(compactRegion(CGPoint(x: 850, y: 560)))

        let wide = HomeHeroMetrics(windowSize: CGSize(width: 1440, height: 900))
        let wideRegion = { HomePreviewHitRegion.contains($0, metrics: wide) }
        XCTAssertTrue(wideRegion(CGPoint(x: 1370, y: 156)))
        XCTAssertTrue(wideRegion(CGPoint(x: 1370, y: 754)))
        XCTAssertTrue(wideRegion(CGPoint(x: 1370, y: 710)))
        XCTAssertTrue(wideRegion(CGPoint(x: 1370, y: 771)))
        XCTAssertFalse(wideRegion(CGPoint(x: 1370, y: 772)))
        XCTAssertFalse(wideRegion(CGPoint(x: 1370, y: 60)))
        XCTAssertFalse(wideRegion(CGPoint(x: 1370, y: 800)))
        XCTAssertFalse(wideRegion(CGPoint(x: 1370, y: 860)))
    }

    func testPreviewHitRegionUsesStrictExposedContentBoundaryAtAllLayouts() {
        let cases: [(size: CGSize, left: CGFloat, start: CGFloat, top: CGFloat, bottom: CGFloat)] = [
            (size: CGSize(width: 900, height: 600), left: 796, start: 828, top: 104, bottom: 484),
            (size: CGSize(width: 1120, height: 700), left: 1016, start: 1056, top: 124, bottom: 584),
            (size: CGSize(width: 1440, height: 900), left: 1267, start: 1323, top: 156, bottom: 772)
        ]
        for item in cases {
            let metrics = HomeHeroMetrics(windowSize: item.size)
            let region = { HomePreviewHitRegion.contains($0, metrics: metrics) }
            XCTAssertFalse(region(CGPoint(x: item.left, y: item.top)))
            XCTAssertFalse(region(CGPoint(x: item.start - 1, y: item.top)))
            XCTAssertFalse(region(CGPoint(x: item.start, y: item.top)))
            XCTAssertTrue(region(CGPoint(x: item.start + 1, y: item.top)))
            XCTAssertTrue(region(CGPoint(x: item.start + 1, y: (item.top + item.bottom) / 2)))
            XCTAssertTrue(region(CGPoint(x: item.start + 1, y: item.bottom - 1)))
            XCTAssertFalse(region(CGPoint(x: item.start + 1, y: item.bottom)))
            XCTAssertFalse(region(CGPoint(x: item.size.width, y: item.top)))
        }
    }

    func testPreviewClickPolicyHandlesSamePointAndCrossBoundaryWithoutControlsOrDrags() {
        let samePoint = CGPoint(x: 850, y: 120)
        XCTAssertTrue(HomePreviewClickPolicy.shouldAdvance(
            start: samePoint, end: samePoint, isControlStart: false, isControlEnd: false))
        XCTAssertTrue(HomePreviewClickPolicy.shouldAdvance(
            start: CGPoint(x: 826, y: 120), end: CGPoint(x: 829, y: 120),
            isControlStart: false, isControlEnd: false))
        XCTAssertFalse(HomePreviewClickPolicy.shouldAdvance(
            start: samePoint, end: CGPoint(x: 858, y: 120),
            isControlStart: false, isControlEnd: false))
        XCTAssertFalse(HomePreviewClickPolicy.shouldAdvance(
            start: samePoint, end: samePoint, isControlStart: true, isControlEnd: false))
        XCTAssertFalse(HomePreviewClickPolicy.shouldAdvance(
            start: samePoint, end: samePoint, isControlStart: false, isControlEnd: true))
    }

    func testPreviewClickSessionCancelsPermanentlyAtEuclideanDragThreshold() {
        let origin = CGPoint(x: 850, y: 270)
        let beyondThreshold: [CGPoint] = [
            CGPoint(x: 7, y: 6), CGPoint(x: 7, y: -6),
            CGPoint(x: -7, y: 6), CGPoint(x: -7, y: -6),
            CGPoint(x: 6, y: 7), CGPoint(x: 6, y: -7),
            CGPoint(x: -6, y: 7), CGPoint(x: -6, y: -7),
            CGPoint(x: 8, y: 0), CGPoint(x: -8, y: 0),
            CGPoint(x: 0, y: 8), CGPoint(x: 0, y: -8)
        ]
        for delta in beyondThreshold {
            var session = HomePreviewClickPolicy.Session()
            session.begin(at: origin)
            session.sample(at: CGPoint(x: origin.x + delta.x, y: origin.y + delta.y))
            XCTAssertFalse(session.end(
                at: origin, isControlStart: false, isControlEnd: false), "delta=\(delta)")
        }

        var withinThreshold = HomePreviewClickPolicy.Session()
        withinThreshold.begin(at: origin)
        withinThreshold.sample(at: CGPoint(x: origin.x + 5, y: origin.y + 5))
        XCTAssertTrue(withinThreshold.end(
            at: CGPoint(x: origin.x + 5, y: origin.y + 5),
            isControlStart: false, isControlEnd: false))

        var returning = HomePreviewClickPolicy.Session()
        returning.begin(at: origin)
        returning.sample(at: CGPoint(x: origin.x + 7, y: origin.y + 6))
        XCTAssertFalse(returning.end(
            at: origin, isControlStart: false, isControlEnd: false))
        returning.begin(at: origin)
        XCTAssertTrue(returning.end(
            at: origin, isControlStart: false, isControlEnd: false))

        var control = HomePreviewClickPolicy.Session()
        control.begin(at: origin)
        XCTAssertFalse(control.end(
            at: origin, isControlStart: false, isControlEnd: true))
    }

    func testBottomControlExclusionUsesActualScrubberFrameAtItsTrueUpperEdge() {
        let compact = CGRect(x: 0, y: 514, width: 900, height: 24)
        XCTAssertEqual(HomeControlLayout.bottomControlStart(scrubberFrame: compact), 514)
        XCTAssertTrue(HomeControlLayout.isBottomControl(pointY: 514, scrubberFrame: compact))
        XCTAssertTrue(HomeControlLayout.isBottomControl(pointY: 515, scrubberFrame: compact))
        XCTAssertFalse(HomeControlLayout.isBottomControl(pointY: 513, scrubberFrame: compact))

        let wide = CGRect(x: 0, y: 814, width: 1440, height: 24)
        XCTAssertEqual(HomeControlLayout.bottomControlStart(scrubberFrame: wide), 814)
        XCTAssertTrue(HomeControlLayout.isBottomControl(pointY: 814, scrubberFrame: wide))
        XCTAssertTrue(HomeControlLayout.isBottomControl(pointY: 815, scrubberFrame: wide))
        XCTAssertFalse(HomeControlLayout.isBottomControl(pointY: 813, scrubberFrame: wide))
    }

    func testPagerHitRegionUsesActualWidthAndSharedOffset() {
        let metrics = HomeHeroMetrics(windowSize: CGSize(width: 900, height: 600))
        let frame = HomePagerLayout.frame(metrics: metrics, total: 13, selectedIndex: 0)

        XCTAssertEqual(frame.minX, 32)
        XCTAssertEqual(frame.minY, 496)
        XCTAssertEqual(frame.height, ResonantPanoramaState.pagerHitHeight)
        XCTAssertTrue(frame.contains(CGPoint(x: 34, y: 498)))
        XCTAssertFalse(frame.contains(CGPoint(x: 500, y: 510)))
    }

    private func render(
        title: HomeHeroTitle,
        originY: CGFloat,
        metrics: HomeHeroMetrics
    ) throws -> CGImage {
        let renderer = ImageRenderer(content:
            ZStack(alignment: .topLeading) {
                Color.black
                title.offset(x: metrics.gutter, y: originY)
            }
            .frame(width: metrics.windowSize.width, height: 500)
        )
        renderer.scale = 1
        return try XCTUnwrap(renderer.cgImage)
    }

    private func firstInkY(_ image: CGImage) throws -> CGFloat {
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try XCTUnwrap(CGContext(
            data: &pixels, width: image.width, height: image.height,
            bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        for y in 0..<image.height {
            for x in 0..<image.width {
                let offset = (y * image.width + x) * 4
                if pixels[offset] > 100 || pixels[offset + 1] > 100 || pixels[offset + 2] > 100 {
                    return CGFloat(y)
                }
            }
        }
        XCTFail("No title ink rendered")
        return 0
    }
}
