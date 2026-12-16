import SwiftUI
import AppKit

public struct ResonantColorValue: Equatable, Sendable {
    public let rgb: UInt32
    public let opacity: Double

    public init(rgb: UInt32, opacity: Double = 1) {
        self.rgb = rgb
        self.opacity = opacity
    }

    public var color: Color {
        Color(rgb: rgb).opacity(opacity)
    }

    public var nsColor: NSColor {
        NSColor(rgb: rgb).withAlphaComponent(opacity)
    }
}

public enum ResonantColorTokens {
    public static let paper = ResonantColorValue(rgb: 0x0E0D0A)
    public static let surfaceElevated = ResonantColorValue(rgb: 0x161512)
    public static let surfaceHover = ResonantColorValue(rgb: 0x1F1D19)
    public static let ink = ResonantColorValue(rgb: 0xF4F1EC)
    public static let ink2 = ResonantColorValue(rgb: 0x8A847B)
    public static let ink3 = ResonantColorValue(rgb: 0x736D64)
    public static let ink4 = ResonantColorValue(rgb: 0x2A2722)
    public static let accent = ResonantColorValue(rgb: 0xFF0080)
    public static let accentHover = ResonantColorValue(rgb: 0xFF2E96)
    public static let accentPressed = ResonantColorValue(rgb: 0xD6006B)
    public static let onAccent = paper
    public static let focusRing = ink
    public static let danger = accent

    public enum OnArt {
        public static let v100 = ResonantColorValue(rgb: 0xF4F1EC, opacity: 1)
        public static let v72 = ResonantColorValue(rgb: 0xF4F1EC, opacity: 0.72)
        public static let v55 = ResonantColorValue(rgb: 0xF4F1EC, opacity: 0.55)
        public static let v40 = ResonantColorValue(rgb: 0xF4F1EC, opacity: 0.40)
        public static let v24 = ResonantColorValue(rgb: 0xF4F1EC, opacity: 0.24)
        public static let v12 = ResonantColorValue(rgb: 0xF4F1EC, opacity: 0.12)
        public static let v05 = ResonantColorValue(rgb: 0xF4F1EC, opacity: 0.05)
    }

    public enum Scrim {
        public static let modal = ResonantColorValue(rgb: 0x000000, opacity: 0.56)
        public static let artTop = ResonantColorValue(rgb: 0x0E0D0A, opacity: 0.72)
        public static let artTopRadii = CGSize(width: 480, height: 200)
        public static let artBottom = ResonantColorValue(rgb: 0x0E0D0A, opacity: 0.86)
        public static let panel = ResonantColorValue(rgb: 0x161512, opacity: 0.96)
    }
}

public extension ResonantColorValue {
    static let paper = ResonantColorTokens.paper
    static let surfaceElevated = ResonantColorTokens.surfaceElevated
    static let surfaceHover = ResonantColorTokens.surfaceHover
    static let ink = ResonantColorTokens.ink
    static let ink2 = ResonantColorTokens.ink2
    static let ink3 = ResonantColorTokens.ink3
    static let ink4 = ResonantColorTokens.ink4
    static let accent = ResonantColorTokens.accent
    static let accentHover = ResonantColorTokens.accentHover
    static let accentPressed = ResonantColorTokens.accentPressed
    static let onAccent = ResonantColorTokens.onAccent
}

public enum ResonantColors {
    public static let paper = ResonantColorTokens.paper.color
    public static let surfaceElevated = ResonantColorTokens.surfaceElevated.color
    public static let surfaceHover = ResonantColorTokens.surfaceHover.color
    public static let ink = ResonantColorTokens.ink.color
    public static let ink2 = ResonantColorTokens.ink2.color
    public static let ink3 = ResonantColorTokens.ink3.color
    public static let ink4 = ResonantColorTokens.ink4.color
    public static let accent = ResonantColorTokens.accent.color
    public static let accentHover = ResonantColorTokens.accentHover.color
    public static let accentPressed = ResonantColorTokens.accentPressed.color
    public static let onAccent = ResonantColorTokens.onAccent.color
    public static let focusRing = ResonantColorTokens.focusRing.color
    public static let danger = ResonantColorTokens.danger.color
    public static let scrimModal = ResonantColorTokens.Scrim.modal.color
    public static let scrimPanel = ResonantColorTokens.Scrim.panel.color

    @available(*, deprecated, renamed: "accent")
    public static let magenta = accent

    public enum OnArt {
        public static let v100 = ResonantColorTokens.OnArt.v100.color
        public static let v72 = ResonantColorTokens.OnArt.v72.color
        public static let v55 = ResonantColorTokens.OnArt.v55.color
        public static let v40 = ResonantColorTokens.OnArt.v40.color
        public static let v24 = ResonantColorTokens.OnArt.v24.color
        public static let v12 = ResonantColorTokens.OnArt.v12.color
        public static let v05 = ResonantColorTokens.OnArt.v05.color
    }

    public static var scrimArtTop: some View {
        let radii = ResonantColorTokens.Scrim.artTopRadii
        return RadialGradient(
            stops: [
                .init(color: ResonantColorTokens.Scrim.artTop.color, location: 0),
                .init(color: ResonantColorTokens.paper.color.opacity(0), location: 1),
            ],
            center: .topLeading,
            startRadius: 0,
            endRadius: radii.width
        )
        .frame(width: radii.width * 2, height: radii.width * 2)
        .scaleEffect(x: 1, y: radii.height / radii.width, anchor: .topLeading)
        .frame(width: radii.width * 2, height: radii.height * 2, alignment: .topLeading)
    }

    public static var scrimArtBottom: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: ResonantColorTokens.paper.color.opacity(0), location: 0.40),
                .init(color: ResonantColorTokens.Scrim.artBottom.color, location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

extension Color {
    init(rgb: UInt32) {
        self.init(
            .sRGB,
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255,
            opacity: 1
        )
    }
}

extension NSColor {
    convenience init(rgb: UInt32) {
        self.init(
            srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}
