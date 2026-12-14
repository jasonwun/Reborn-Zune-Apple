import AppKit
import CoreText
import SwiftUI

@MainActor
enum HomeTitleTypography {
    static func font(size: CGFloat, isCJK: Bool, light: Bool) -> NSFont {
        ResonantFontRegistrar.ensureRegistered()
        if isCJK { return .systemFont(ofSize: size, weight: .light) }
        let name = light ? "BarlowCondensed-Light" : "BarlowCondensed-ExtraLight"
        return NSFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: light ? .light : .ultraLight)
    }

    static func width(_ text: String, size: CGFloat, isCJK: Bool, light: Bool) -> CGFloat {
        let attributes = self.attributes(text: text, size: size, isCJK: isCJK, light: light)
        return NSAttributedString(string: text, attributes: attributes).size().width + 2
    }

    static func leadingInk(_ text: String, size: CGFloat, isCJK: Bool, light: Bool) -> CGFloat {
        imageBounds(text, size: size, isCJK: isCJK, light: light).minX
    }

    static func originY(
        firstLine: String,
        size: CGFloat,
        lineHeight: CGFloat,
        isCJK: Bool,
        light: Bool,
        titleTop: CGFloat
    ) -> CGFloat {
        let font = font(size: size, isCJK: isCJK, light: light)
        let glyphTop = imageBounds(firstLine, size: size, isCJK: isCJK, light: light).maxY
        let correction = (lineHeight - font.ascender + font.descender) / 2
            + font.ascender - glyphTop
        return titleTop - correction
    }

    static func inkBottom(
        _ lastLine: String,
        size: CGFloat,
        lineHeight: CGFloat,
        isCJK: Bool,
        light: Bool
    ) -> CGFloat {
        let font = font(size: size, isCJK: isCJK, light: light)
        let glyphBottom = imageBounds(lastLine, size: size, isCJK: isCJK, light: light).minY
        return (lineHeight - font.ascender + font.descender) / 2
            + font.ascender - glyphBottom
    }

    static func actionRowSpacing(
        lastLine: String,
        size: CGFloat,
        lineHeight: CGFloat,
        isCJK: Bool,
        light: Bool,
        hasEdition: Bool
    ) -> CGFloat {
        guard !hasEdition else { return 8 }
        let overflow = inkBottom(
            lastLine, size: size, lineHeight: lineHeight,
            isCJK: isCJK, light: light) - lineHeight
        return max(12, overflow + 12)
    }

    private static func attributes(
        text: String,
        size: CGFloat,
        isCJK: Bool,
        light: Bool
    ) -> [NSAttributedString.Key: Any] {
        [
            .font: font(size: size, isCJK: isCJK, light: light),
            .kern: isCJK ? 0 : size * -0.035,
        ]
    }

    private static func imageBounds(
        _ text: String,
        size: CGFloat,
        isCJK: Bool,
        light: Bool
    ) -> CGRect {
        let attributed = NSAttributedString(
            string: text,
            attributes: attributes(text: text, size: size, isCJK: isCJK, light: light))
        return CTLineGetImageBounds(CTLineCreateWithAttributedString(attributed), nil)
    }
}

struct HomeHeroTitle: View {
    let title: String
    let layout: HomeTitleLayout
    let metrics: HomeHeroMetrics

    private var font: NSFont {
        HomeTitleTypography.font(
            size: layout.fontSize, isCJK: layout.isCJK, light: layout.usesLightWeight)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(layout.lines.enumerated()), id: \.offset) { index, line in
                Text(line)
                    .font(Font(font))
                    .tracking(layout.isCJK ? 0 : layout.fontSize * -0.035)
                    .foregroundColor(index == 0 ? ResonantColors.ink : ResonantColors.ink.opacity(0.55))
                    .lineLimit(1)
                    .fixedSize()
                    .offset(x: -HomeTitleTypography.leadingInk(
                        line, size: layout.fontSize,
                        isCJK: layout.isCJK, light: layout.usesLightWeight))
                    .frame(height: layout.lineHeight, alignment: .leading)
            }
            if let edition = layout.edition, !edition.isEmpty {
                Text(layout.isCJK ? edition : edition.lowercased())
                    .font(ResonantFont.display(metrics.compact ? 20 : 24, weight: .regular))
                    .foregroundColor(ResonantColors.ink.opacity(0.72))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.top, metrics.compact ? 8 : 12)
                    .frame(height: metrics.compact ? 32 : 44, alignment: .topLeading)
            }
        }
        .frame(width: metrics.titleWidth, alignment: .topLeading)
        .help(title)
        .accessibilityLabel(title)
    }

    var measuredWidth: CGFloat {
        layout.lines.map {
            HomeTitleTypography.width(
                $0, size: layout.fontSize,
                isCJK: layout.isCJK, light: layout.usesLightWeight)
        }.max() ?? 0
    }

    var originY: CGFloat {
        HomeTitleTypography.originY(
            firstLine: layout.lines.first ?? title,
            size: layout.fontSize, lineHeight: layout.lineHeight,
            isCJK: layout.isCJK, light: layout.usesLightWeight,
            titleTop: metrics.titleTop)
    }
}

enum HomeArtworkTint {
    static func color(album: Album) -> Color {
        guard let data = album.artworkData, let image = NSImage(data: data),
              let samples = samples(image) else {
            let hue = SeededRNG(seed: album.id).peek(at: 0)
            return Color(hue: hue, saturation: 0.25, brightness: 0.48)
        }
        var x = 0.0
        var y = 0.0
        for sample in samples {
            let hue = sample.hue * .pi / 180
            let weight = sample.saturation * sample.saturation * sample.brightness
            x += cos(hue) * weight
            y += sin(hue) * weight
        }
        let hue = atan2(y, x) + 0.35
        let strength = min(1, hypot(x, y) / 144 * 5)
        return oklch(lightness: 0.56, chroma: 0.035 + 0.085 * strength, hue: hue)
    }

    private static func samples(_ image: NSImage) -> [(hue: CGFloat, saturation: CGFloat, brightness: CGFloat)]? {
        guard let context = CGContext(
            data: nil, width: 12, height: 12, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        var rect = NSRect(origin: .zero, size: NSSize(width: 12, height: 12))
        guard let source = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }
        context.draw(source, in: CGRect(x: 0, y: 0, width: 12, height: 12))
        guard let data = context.data else { return nil }
        let pixels = data.bindMemory(to: UInt8.self, capacity: 12 * 12 * 4)
        var result: [(CGFloat, CGFloat, CGFloat)] = []
        for index in stride(from: 0, to: 12 * 12 * 4, by: 4) {
            let color = NSColor(
                calibratedRed: CGFloat(pixels[index]) / 255,
                green: CGFloat(pixels[index + 1]) / 255,
                blue: CGFloat(pixels[index + 2]) / 255,
                alpha: 1).usingColorSpace(.deviceRGB)
            guard let color else { continue }
            result.append((color.hueComponent * 360, color.saturationComponent, color.brightnessComponent))
        }
        return result
    }

    private static func oklch(lightness: Double, chroma: Double, hue: Double) -> Color {
        let a = cos(hue) * chroma
        let b = sin(hue) * chroma
        let l = pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(lightness - 0.0894841775 * a - 1.291485548 * b, 3)
        let linearR = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
        let linearG = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
        let linearB = -0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s
        return Color(red: gamma(linearR), green: gamma(linearG), blue: gamma(linearB))
    }

    private static func gamma(_ value: Double) -> Double {
        let clamped = min(max(value, 0), 1)
        return clamped <= 0.0031308 ? clamped * 12.92 : 1.055 * pow(clamped, 1 / 2.4) - 0.055
    }
}

struct HomeHeroBackground: View {
    let album: Album
    let relativePosition: CGFloat
    let reduceMotion: Bool
    let detail: Bool

    @Environment(\.resonantWindowSize) private var windowSize

    var body: some View {
        let side = windowSize.width + 448
        let drift = HomeHeroMotion.offset(
            layer: .background, relativePosition: relativePosition,
            panelWidth: windowSize.width, titleWidth: 0,
            rowIndex: 0, reduceMotion: reduceMotion)
        let distance = abs(relativePosition)
        CoverArt(entry: album.coverEntry, castsShadow: false)
            .saturation(0)
            .contrast(1.1)
            .overlay(Rectangle().fill(HomeArtworkTint.color(album: album)).blendMode(.multiply))
            .frame(width: side, height: side)
            .offset(x: -224 + drift, y: (windowSize.height - side) * 0.31)
            .frame(width: windowSize.width, height: windowSize.height, alignment: .topLeading)
            .clipped()
            .opacity(reduceMotion ? max(0, 1 - distance) : (relativePosition <= 0 ? 1 : max(0, 1 - distance)))
            .zIndex(relativePosition <= 0 ? 0 : 1)
            .accessibilityHidden(true)
    }
}

struct HomeHeroShade: View {
    let detail: Bool

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    ResonantColors.paper.opacity(detail ? 0.84 : 0.72),
                    ResonantColors.paper.opacity(detail ? 0.68 : 0.35),
                    ResonantColors.paper.opacity(detail ? 0.62 : 0.2),
                ],
                startPoint: .leading, endPoint: .trailing)
            LinearGradient(
                colors: [ResonantColors.paper.opacity(0), ResonantColors.paper.opacity(detail ? 0.94 : 0.85)],
                startPoint: .top, endPoint: .bottom)
        }
        .allowsHitTesting(false)
    }
}
