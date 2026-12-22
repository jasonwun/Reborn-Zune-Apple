import SwiftUI

public enum PivotNavLayout {
    public static func topPadding(windowWidth: CGFloat) -> CGFloat { windowWidth < 1000 ? 36 : 48 }
    public static func height(windowWidth: CGFloat) -> CGFloat { windowWidth < 1000 ? 80 : 104 }
    public static func fontSize(windowWidth: CGFloat) -> CGFloat { windowWidth < 1000 ? 32 : 40 }
    public static func lineHeight(windowWidth: CGFloat) -> CGFloat { windowWidth < 1000 ? 40 : 48 }
    public static func gap(windowWidth: CGFloat) -> CGFloat { windowWidth < 1000 ? 28 : 40 }
}

public struct PivotNav: View {
    let router: ResonantRouter
    let spacing: ResonantSpacing
    let topPadding: CGFloat?
    let height: CGFloat?

    @Environment(\.resonantWindowSize) private var windowSize
    @Environment(\.openSettings) private var openSettings

    public init(
        router: ResonantRouter,
        spacing: ResonantSpacing,
        topPadding: CGFloat? = nil,
        height: CGFloat? = nil
    ) {
        self.router = router
        self.spacing = spacing
        self.topPadding = topPadding
        self.height = height
    }

    public var body: some View {
        let gutter = windowSize.width < 1000
            ? ResonantWindowTokens.compactGutter
            : (windowSize.width < 1280 ? ResonantWindowTokens.regularGutter : ResonantWindowTokens.wideGutter)
        HStack(spacing: PivotNavLayout.gap(windowWidth: windowSize.width)) {
            ForEach(PivotID.allCases) { pivot in
                PivotButton(pivot: pivot, router: router)
            }
            Spacer(minLength: 16)
            PivotSettingsButton { openSettings() }
        }
        .padding(.leading, gutter - 2)
        .padding(.trailing, gutter)
        .padding(.top, topPadding ?? PivotNavLayout.topPadding(windowWidth: windowSize.width))
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: height ?? PivotNavLayout.height(windowWidth: windowSize.width), alignment: .top)
        .accessibilityElement(children: .contain)
    }
}

public enum PivotID: String, CaseIterable, Identifiable, Hashable, Sendable {
    case home, albums, playlists, artists, search
    public var id: String { rawValue }

    var route: ResonantRouter.Route {
        switch self {
        case .home: .home
        case .albums: .albums
        case .playlists: .playlists
        case .artists: .artists
        case .search: .search
        }
    }

    static func from(route: ResonantRouter.Route) -> PivotID? {
        guard let pivot = route.pivot else { return nil }
        return PivotID.allCases.first(where: { $0.route == pivot })
    }

    var label: String { rawValue }
}

struct PivotSettingsButton: View {
    let action: () -> Void
    @Environment(\.resonantWindowSize) private var windowSize

    var body: some View {
        Button(action: action) {
            Image(systemName: "gearshape")
                .font(.system(size: 16, weight: .regular))
                .foregroundColor(ResonantColors.ink2)
                .frame(width: 36, height: PivotNavLayout.lineHeight(windowWidth: windowSize.width))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .resonantFocusable()
        .resonantKeyboardActivation(action: action)
        .help("Settings (⌘,)")
        .accessibilityLabel("Settings")
    }
}

struct PivotButton: View {
    let pivot: PivotID
    let router: ResonantRouter
    @State private var hovering = false
    @Environment(\.resonantWindowSize) private var windowSize

    var body: some View {
        let active = router.activePivot == pivot.route
        Button { router.go(pivot.route) } label: {
            Text(pivot.label)
                .font(ResonantFont.display(
                    PivotNavLayout.fontSize(windowWidth: windowSize.width), weight: .light))
                .tracking(PivotNavLayout.fontSize(windowWidth: windowSize.width) * -0.01)
                .foregroundColor(active
                                 ? ResonantColors.ink
                                 : ResonantColors.ink.opacity(hovering ? 0.72 : 0.55))
                .fixedSize()
                .frame(height: PivotNavLayout.lineHeight(windowWidth: windowSize.width))
                .contentShape(Rectangle())
                .animation(.easeInOut(duration: 0.14), value: hovering)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .resonantFocusable()
        .resonantKeyboardActivation { router.go(pivot.route) }
        .accessibilityIdentifier("pivot-\(pivot.rawValue)")
        .onKeyPress(.leftArrow) {
            move(by: -1)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            move(by: 1)
            return .handled
        }
    }

    private func move(by offset: Int) {
        let pivots = PivotID.allCases
        guard let index = pivots.firstIndex(of: pivot) else { return }
        let destination = min(max(0, index + offset), pivots.count - 1)
        router.go(pivots[destination].route)
    }
}
