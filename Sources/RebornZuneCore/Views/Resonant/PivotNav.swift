import AppKit
import SwiftUI

public struct PivotNav: View {
    let router: ResonantRouter
    let spacing: ResonantSpacing

    @Environment(\.resonantLayout) private var layout
    @Environment(\.resonantWindowSize) private var windowSize

    public init(router: ResonantRouter, spacing: ResonantSpacing) {
        self.router = router
        self.spacing = spacing
    }

    public var body: some View {
        let compact = windowSize.width < 1000
        let topPadding = compact ? 24 : 56 * layout.windowScale
        let bottomPadding = compact ? 4 : 8 * layout.windowScale
        let row = HStack(spacing: 56) {
            BackChevron(router: router)
            ForEach(PivotID.allCases) { pivot in
                PivotButton(pivot: pivot, router: router)
            }
            Spacer(minLength: 0)
        }

        if layout.arrangementDriven {
            ScrollView(.horizontal, showsIndicators: false) { row }
                .padding(.leading, spacing.padX)
                .padding(.trailing, spacing.padX)
                .padding(.top, topPadding)
                .padding(.bottom, bottomPadding)
        } else {
            row
                .padding(.leading, spacing.padX)
                .padding(.trailing, spacing.padX)
                .padding(.top, topPadding)
                .padding(.bottom, bottomPadding)
        }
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

private struct PivotButton: View {
    let pivot: PivotID
    let router: ResonantRouter
    @State private var hovering = false
    @FocusState private var focused: Bool
    @State private var focusVisible = false
    @Environment(\.resonantWindowSize) private var windowSize

    var body: some View {
        let active = router.activePivot == pivot.route
        let style: ResonantTextStyle = windowSize.width < 1000 ? .display5 : .display4
        Button { router.go(pivot.route) } label: {
            ResonantText(
                pivot.label,
                style: style,
                color: active ? ResonantColors.ink : hovering ? ResonantColors.ink2 : ResonantColors.ink3
            )
            .fixedSize()
            .frame(height: style.size)
            .contentShape(Rectangle())
            .animation(.easeInOut(duration: 0.14), value: hovering)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onChange(of: focused) { _, newValue in
            focusVisible = newValue && NSApp.currentEvent?.type == .keyDown
        }
        .onKeyPress(.leftArrow) {
            move(by: -1)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            move(by: 1)
            return .handled
        }
        .onKeyPress { _ in
            focusVisible = focused
            return .ignored
        }
        .simultaneousGesture(TapGesture().onEnded { focusVisible = false })
        .overlay {
            Rectangle()
                .strokeBorder(ResonantColors.focusRing, lineWidth: 2)
                .padding(-3)
                .opacity(focusVisible ? 1 : 0)
                .allowsHitTesting(false)
        }
        .padding(4)
    }

    private func move(by offset: Int) {
        let pivots = PivotID.allCases
        guard let index = pivots.firstIndex(of: pivot) else { return }
        let destination = min(max(0, index + offset), pivots.count - 1)
        router.go(pivots[destination].route)
    }
}

private struct BackChevron: View {
    let router: ResonantRouter
    @State private var hovering = false

    var body: some View {
        let active = router.canGoBack
        Button {
            if active { router.back() }
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 22, weight: .light))
                .frame(width: 38, height: 38)
                .foregroundColor(active && hovering ? ResonantColors.accent : ResonantColors.ink)
                .offset(x: active && hovering ? -3 : 0, y: 6)
                .opacity(active ? 1 : 0.25)
                .animation(.easeInOut(duration: 0.14), value: hovering)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!active)
        .onHover { hovering = $0 }
        .resonantFocusable()
        .padding(ResonantFocusTokens.layoutClearance)
        .help(active
              ? (router.backLabel.map { "Back to \($0.lowercased())" } ?? "Back")
              : "")
    }
}
