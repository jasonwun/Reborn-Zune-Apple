import AppKit
import SwiftUI

public struct FilterChipRow<Value: Hashable>: View {
    public let label: String
    public let value: Value
    public let options: [(Value, String)]
    public let onChange: (Value) -> Void

    @FocusState private var focusedIndex: Int?
    @State private var focusVisibility = ResonantFocusVisibility()

    public init(label: String, value: Value,
                options: [(Value, String)],
                onChange: @escaping (Value) -> Void) {
        self.label = label
        self.value = value
        self.options = options
        self.onChange = onChange
    }

    public var body: some View {
        HStack(spacing: 18) {
            ResonantText(label, style: .labelM, color: ResonantColors.ink3)
                .frame(width: 74, alignment: .leading)

            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(Array(options.enumerated()), id: \.offset) { index, pair in
                    ResonantFilterChip(
                        label: pair.1,
                        selected: pair.0 == value,
                        action: { onChange(pair.0) }
                    )
                    .focusable()
                    .focused($focusedIndex, equals: index)
                    .focusEffectDisabled()
                    .resonantFocusRing(visible: focusVisibility.isVisible && focusedIndex == index)
                    .onKeyPress(.leftArrow) {
                        moveFocus(from: index, by: -1)
                        return .handled
                    }
                    .onKeyPress(.rightArrow) {
                        moveFocus(from: index, by: 1)
                        return .handled
                    }
                    .onKeyPress(.space) {
                        onChange(pair.0)
                        return .handled
                    }
                    .onKeyPress { _ in
                        focusVisibility.keyPressed(focused: focusedIndex != nil)
                        return .ignored
                    }
                    .simultaneousGesture(TapGesture().onEnded { focusVisibility.pointerPressed() })
                }
            }
        }
        .frame(minHeight: 44, alignment: .center)
        .onAppear { ResonantFocusInputMonitor.shared.install() }
        .onChange(of: focusedIndex) { _, newValue in
            focusVisibility.focusChanged(
                newValue != nil,
                source: ResonantFocusInputMonitor.shared.focusChangeSource
            )
        }
    }

    private func moveFocus(from index: Int, by offset: Int) {
        let destination = min(max(0, index + offset), options.count - 1)
        focusedIndex = destination
        focusVisibility.keyboardFocusChanged(true)
        onChange(options[destination].0)
    }
}

private struct ResonantFilterChip: View {
    let label: String
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            ResonantText(label, style: .labelM, color: foreground)
                .padding(.horizontal, 16)
                .frame(minHeight: 36)
                .background(hovering ? ResonantColors.surfaceHover : .clear)
                .overlay(Rectangle().strokeBorder(hovering ? ResonantColors.ink2 : ResonantColors.ink4, lineWidth: 1))
                .overlay(alignment: .bottom) {
                    if selected {
                        Rectangle().fill(ResonantColors.accent).frame(height: 2)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeInOut(duration: 0.14), value: hovering)
    }

    private var foreground: Color {
        guard isEnabled else { return ResonantColors.ink3 }
        return selected ? ResonantColors.ink : ResonantColors.ink2
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var lineW: CGFloat = 0
        var totalH: CGFloat = 0
        var lineH: CGFloat = 0
        var maxW: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if lineW + size.width > width, lineW > 0 {
                totalH += lineH + lineSpacing
                maxW = max(maxW, lineW - spacing)
                lineW = 0
                lineH = 0
            }
            lineW += size.width + spacing
            lineH = max(lineH, size.height)
        }
        totalH += lineH
        maxW = max(maxW, lineW - spacing)
        return CGSize(width: min(maxW, width), height: totalH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var lineH: CGFloat = 0
        let maxX = bounds.maxX
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > maxX, x > bounds.minX {
                x = bounds.minX
                y += lineH + lineSpacing
                lineH = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            lineH = max(lineH, size.height)
        }
    }
}
