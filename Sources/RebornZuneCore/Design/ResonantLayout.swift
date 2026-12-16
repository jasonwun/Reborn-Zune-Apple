import SwiftUI

/// Captures the surface the app is being rendered into so spacing /
/// typography can adapt without every view re-checking the screen.
/// Published as an `@Environment` value by the macOS app root as a
/// screen-fixed layout (`mac(screen:)`). Views rendered without that
/// injection (previews, tests) see `unwiredDefault`.
public enum ResonantWindowGeometry {
    public static let minimumFrameSize = CGSize(width: 900, height: 600)

    public static func clampedFrameSize(_ requested: CGSize) -> CGSize {
        CGSize(
            width: max(requested.width, minimumFrameSize.width),
            height: max(requested.height, minimumFrameSize.height)
        )
    }
}

public enum ResonantWindowTokens {
    public static let titlebarDragHeight: CGFloat = 28
    public static let trafficLightClearX: CGFloat = 96
    public static let nowPlayingBackButtonSize: CGFloat = 36
    public static let upNextRailWidth: CGFloat = 320
    public static let upNextDrawerWidth: CGFloat = 360
    public static let upNextRailTop: CGFloat = 72
    public static let upNextRailBottom: CGFloat = 22
    public static let upNextRailContentGap: CGFloat = 32
    public static let compactGutter: CGFloat = 32
    public static let regularGutter: CGFloat = 40
    public static let wideGutter: CGFloat = 56
    public static let miniPlayerHeight: CGFloat = 72

    public static func gutter(windowWidth: CGFloat) -> CGFloat {
        if windowWidth < 1000 { return compactGutter }
        if windowWidth < 1280 { return regularGutter }
        return wideGutter
    }
}

public struct ResonantLayout: Equatable, Sendable {
    /// Multiplier for non-display text (body, mono tags, meta lines,
    /// rail copy, eyebrows). Display type (HUGE TITLE, pivot row,
    /// large ResonantFont.display sizes) uses `displayFontScale`
    /// instead.
    public let textScale: CGFloat

    /// Multiplier for display type — the panorama hero title,
    /// pivot row labels, and large detail titles, calibrated for the
    /// 1440pt design canvas.
    public let displayFontScale: CGFloat

    /// Elastic multiplier for fixed point sizes inherited from the
    /// 1440pt design canvas (panorama peek strip, rail columns, cover
    /// frames, grid minimums, chrome paddings). **1.0 on the unwired
    /// default** so pre-M15 visuals stay bit-identical; on macOS it is
    /// fixed per hardware screen (see `mac(screen:)`) — M15.1: window
    /// resizes reflow layout, they never rescale sizes.
    public let windowScale: CGFloat

    /// true for the macOS layout (M15.1): size tokens are screen-fixed
    /// and views must respond to `\.resonantWindowSize` by reflowing
    /// arrangement (column counts, panel stacking, internal scrolling)
    /// instead of scaling sizes. false on the unwired default, which
    /// keeps the legacy proportional behavior bit-identically.
    public let arrangementDriven: Bool

    private init(textScale: CGFloat, displayFontScale: CGFloat,
                 windowScale: CGFloat, arrangementDriven: Bool) {
        self.textScale = textScale
        self.displayFontScale = displayFontScale
        self.windowScale = windowScale
        self.arrangementDriven = arrangementDriven
    }

    /// Layout seen by views rendered without a `.mac(screen:)` injection
    /// (pre-M15 Mac behavior). Values are contractual (M13).
    public static let unwiredDefault = ResonantLayout(
        textScale: 1.15,
        displayFontScale: 0.92,
        windowScale: 1.0,
        arrangementDriven: false
    )

    /// Screen-fixed macOS scale (M15.1), derived **once** from the
    /// hardware screen the window is on:
    ///   scale            = clamp(screenWidth / 1440, 0.9, 1.15)
    ///   displayFontScale = scale
    ///   windowScale      = scale
    ///   textScale        = min(scale, 1.1)
    /// A 1512-pt screen yields 1.05. Window resizes must NOT change
    /// these tokens — they reflow arrangement instead (callers read
    /// `\.resonantWindowSize` for discrete layout decisions). Re-invoke
    /// only when the window moves to a different screen.
    public static func mac(screen: CGSize) -> ResonantLayout {
        let scale = min(max(screen.width / 1440, 0.9), 1.15)
        return ResonantLayout(
            textScale: min(scale, 1.1),
            displayFontScale: scale,
            windowScale: scale,
            arrangementDriven: true
        )
    }
}

private struct ResonantLayoutKey: EnvironmentKey {
    static let defaultValue = ResonantLayout.unwiredDefault
}

private struct ResonantWindowSizeKey: EnvironmentKey {
    static let defaultValue = CGSize(width: 1440, height: 900)
}

/// Hardware screen size. Injected at the macOS app root (re-derived only
/// when the window moves to another screen); nil elsewhere. M16.1: the
/// tile wall reads it to size its frozen arrangement so any window size
/// up to full-screen stays covered.
private struct ResonantScreenSizeKey: EnvironmentKey {
    static let defaultValue: CGSize? = nil
}

public extension EnvironmentValues {
    var resonantLayout: ResonantLayout {
        get { self[ResonantLayoutKey.self] }
        set { self[ResonantLayoutKey.self] = newValue }
    }

    /// Live window/content size, published by the root GeometryReader.
    /// macOS views use it for discrete reflow decisions (column counts,
    /// panel visibility) — never as a size multiplier (M15.1).
    var resonantWindowSize: CGSize {
        get { self[ResonantWindowSizeKey.self] }
        set { self[ResonantWindowSizeKey.self] = newValue }
    }

    /// Hardware screen size (macOS root injects; nil when unwired).
    var resonantScreenSize: CGSize? {
        get { self[ResonantScreenSizeKey.self] }
        set { self[ResonantScreenSizeKey.self] = newValue }
    }
}
