import AppKit
import SwiftUI

public enum ResonantFocusTokens {
    public static let ringWidth: CGFloat = 2
    public static let ringOffset: CGFloat = 2
    public static let layoutClearance: CGFloat = 4
}

private struct ResonantFocusEnabledKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    var resonantFocusEnabled: Bool {
        get { self[ResonantFocusEnabledKey.self] }
        set { self[ResonantFocusEnabledKey.self] = newValue }
    }
}

@MainActor
final class ResonantFocusInputMonitor {
    static let shared = ResonantFocusInputMonitor()
    private var monitor: Any?
    private(set) var lastInputWasKeyboard = false

    var focusChangeSource: ResonantFocusChangeSource {
        if lastInputWasKeyboard || NSApp.currentEvent?.type == .keyDown {
            return .keyboard
        }
        switch NSApp.currentEvent?.type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            return .pointer
        default:
            return .deferred
        }
    }

    func install() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(
            matching: [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { event in
            MainActor.assumeIsolated {
                ResonantFocusInputMonitor.shared.lastInputWasKeyboard = event.type == .keyDown
            }
            return event
        }
    }
}

enum ResonantFocusChangeSource {
    case keyboard
    case pointer
    case deferred
}

struct ResonantFocusVisibility {
    private(set) var isVisible = false
    private var keyboardNavigation = false

    mutating func focusChanged(_ focused: Bool) {
        isVisible = focused && keyboardNavigation
    }

    mutating func focusChanged(_ focused: Bool, source: ResonantFocusChangeSource) {
        switch source {
        case .keyboard:
            keyboardFocusChanged(focused)
        case .pointer:
            pointerPressed()
            focusChanged(focused)
        case .deferred:
            focusChanged(focused)
        }
    }

    mutating func keyboardFocusChanged(_ focused: Bool) {
        keyboardNavigation = true
        isVisible = focused
    }

    mutating func keyPressed(focused: Bool) {
        keyboardFocusChanged(focused)
    }

    mutating func pointerPressed() {
        keyboardNavigation = false
        isVisible = false
    }
}

private struct ResonantKeyboardActivation: ViewModifier {
    let keys: Set<KeyEquivalent>
    let action: (() -> Void)?
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .onKeyPress(keys: keys, phases: .down) { _ in
                guard isEnabled, let action else { return .ignored }
                action()
                return .handled
            }
    }
}

private struct ResonantFocusable: ViewModifier {
    let externalFocus: FocusState<Bool>.Binding?
    let externalVisibility: Binding<Bool>?
    let drawsRing: Bool
    @Environment(\.resonantFocusEnabled) private var focusEnabled
    @FocusState private var focused: Bool
    @State private var visibility = ResonantFocusVisibility()

    private var focusBinding: FocusState<Bool>.Binding { externalFocus ?? $focused }

    func body(content: Content) -> some View {
        content
            .focusable(focusEnabled)
            .focused(focusBinding)
            .focusEffectDisabled()
            .onAppear { ResonantFocusInputMonitor.shared.install() }
            .onChange(of: focusBinding.wrappedValue) { _, newValue in
                visibility.focusChanged(
                    newValue,
                    source: ResonantFocusInputMonitor.shared.focusChangeSource
                )
                publishVisibility()
            }
            .onKeyPress { _ in
                visibility.keyPressed(focused: focusBinding.wrappedValue)
                publishVisibility()
                return .ignored
            }
            .simultaneousGesture(TapGesture().onEnded {
                visibility.pointerPressed()
                publishVisibility()
            })
            .resonantFocusRing(visible: drawsRing && visibility.isVisible)
    }

    private func publishVisibility() {
        externalVisibility?.wrappedValue = visibility.isVisible
    }
}

extension View {
    /// Buttons, links, and cards activate on Space and Return; playable rows request Return only.
    /// Unrequested keys and nil actions remain unhandled so container playback shortcuts still work.
    public func resonantKeyboardActivation(
        keys: Set<KeyEquivalent> = [.space, .return],
        action: (() -> Void)?
    ) -> some View {
        modifier(ResonantKeyboardActivation(keys: keys, action: action))
    }

    public func resonantFocusable() -> some View {
        modifier(ResonantFocusable(externalFocus: nil, externalVisibility: nil, drawsRing: true))
    }

    public func resonantFocusable(focused: FocusState<Bool>.Binding) -> some View {
        modifier(ResonantFocusable(externalFocus: focused, externalVisibility: nil, drawsRing: true))
    }

    public func resonantFocusable(
        focused: FocusState<Bool>.Binding,
        focusVisible: Binding<Bool>
    ) -> some View {
        modifier(ResonantFocusable(
            externalFocus: focused,
            externalVisibility: focusVisible,
            drawsRing: false
        ))
    }

    public func resonantFocusRing(visible: Bool) -> some View {
        overlay {
            Rectangle()
                .strokeBorder(ResonantColors.focusRing, lineWidth: ResonantFocusTokens.ringWidth)
                .padding(-(ResonantFocusTokens.ringOffset + ResonantFocusTokens.ringWidth / 2))
                .opacity(visible ? 1 : 0)
                .allowsHitTesting(false)
        }
    }
}

public struct ResonantPlayDisc: View {
    let title: String
    let action: () -> Void

    public init(title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: "play.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(ResonantColors.onAccent)
                .frame(width: 40, height: 40)
                .background(Circle().fill(ResonantColors.accent))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .help(title)
        .resonantFocusable()
        .resonantKeyboardActivation(action: action)
    }
}
