import AppKit
import SwiftUI

public struct ResonantIconButton: View {
    public enum Palette: Sendable {
        case standard
        case onArt

        var foreground: Color {
            self == .onArt ? ResonantColors.OnArt.v72 : ResonantColors.ink2
        }

        var hoverForeground: Color {
            self == .onArt ? ResonantColors.OnArt.v100 : ResonantColors.ink
        }

        var hoverBackground: Color {
            self == .onArt ? ResonantColors.OnArt.v05 : ResonantColors.surfaceHover
        }
    }

    let systemName: String
    let label: String
    let size: CGFloat
    let palette: Palette
    let active: Bool
    let action: () -> Void

    @FocusState private var focused: Bool
    @State private var focusVisible = false

    private var screenshotFocusRequested: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["REBORN_ZUNE_DEBUG_FOCUS"] == label.lowercased()
        #else
        false
        #endif
    }

    public init(
        systemName: String,
        label: String,
        size: CGFloat = 36,
        palette: Palette = .standard,
        active: Bool = false,
        action: @escaping () -> Void
    ) {
        self.systemName = systemName
        self.label = label
        self.size = size
        self.palette = palette
        self.active = active
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .regular))
                .frame(width: size, height: size)
                .contentShape(Rectangle())
        }
        .buttonStyle(ResonantIconButtonStyle(palette: palette, active: active))
        .resonantKeyboardActivation(action: action)
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onChange(of: focused) { _, newValue in
            focusVisible = newValue && (screenshotFocusRequested || NSApp.currentEvent?.type == .keyDown)
        }
        .onAppear {
            guard screenshotFocusRequested else { return }
            focused = true
            focusVisible = true
        }
        .onKeyPress { _ in
            focusVisible = focused
            return .ignored
        }
        .simultaneousGesture(TapGesture().onEnded { focusVisible = false })
        .overlay {
            Rectangle()
                .strokeBorder(ResonantColors.focusRing, lineWidth: ResonantButtonStyle.focusRingWidth)
                .padding(-(ResonantButtonStyle.focusRingOffset + ResonantButtonStyle.focusRingWidth / 2))
                .opacity(focusVisible ? 1 : 0)
                .allowsHitTesting(false)
        }
        .accessibilityLabel(label)
        .help(label)
    }
}

private struct ResonantIconButtonStyle: ButtonStyle {
    let palette: ResonantIconButton.Palette
    let active: Bool
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(
                configuration.isPressed || active
                    ? ResonantColors.accent
                    : hovering ? palette.hoverForeground : palette.foreground
            )
            .background(hovering || configuration.isPressed ? palette.hoverBackground : .clear)
            .onHover { hovering = $0 }
            .animation(.easeInOut(duration: 0.14), value: hovering)
            .animation(.easeInOut(duration: 0.08), value: configuration.isPressed)
    }
}
