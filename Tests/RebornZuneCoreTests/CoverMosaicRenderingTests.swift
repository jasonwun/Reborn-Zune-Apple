import CoreGraphics
import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import XCTest
@testable import RebornZuneCore

@MainActor
final class CoverMosaicRenderingTests: XCTestCase {
    func testRenderedMosaicReachesAllFourCornersForEveryCoverCount() throws {
        for count in 1...4 {
            let entries = try (0..<count).map { index in
                CoverArt.Entry(
                    seed: "cover-\(index)",
                    palette: [.white, .white, .white],
                    monogram: "",
                    artworkData: try Self.solidArtwork(index: index))
            }
            let renderer = ImageRenderer(
                content: CoverMosaic(entries: entries)
                    .frame(width: 200, height: 200))
            renderer.scale = 1
            let image = try XCTUnwrap(renderer.cgImage)

            for point in [(10, 10), (190, 10), (10, 190), (190, 190)] {
                let alpha = try Self.alpha(image, x: point.0, y: point.1)
                XCTAssertEqual(alpha, 255, "\(count) covers missing at \(point)")
            }
        }
    }

    private static func solidArtwork(index: Int) throws -> Data {
        let context = CGContext(
            data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let value = CGFloat(index + 1) / 4
        context.setFillColor(CGColor(red: value, green: 0.4, blue: 1 - value, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(
            data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try XCTUnwrap(context.makeImage()), nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }

    private static func alpha(_ image: CGImage, x: Int, y: Int) throws -> UInt8 {
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try XCTUnwrap(CGContext(
            data: &pixels, width: image.width, height: image.height,
            bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return pixels[(y * image.width + x) * 4 + 3]
    }
}
