import AppKit
import SwiftUI

struct AlbumMenuEntry {
    let title: String
    let action: (() -> Void)?
    let children: [AlbumMenuEntry]
    let isDivider: Bool
    let isEnabled: Bool

    init(
        title: String,
        action: (() -> Void)? = nil,
        children: [AlbumMenuEntry] = [],
        isEnabled: Bool = true
    ) {
        self.title = title
        self.action = action
        self.children = children
        self.isDivider = false
        self.isEnabled = isEnabled
    }

    private init() {
        self.title = ""
        self.action = nil
        self.children = []
        self.isDivider = true
        self.isEnabled = true
    }

    static func divider() -> AlbumMenuEntry { AlbumMenuEntry() }

    static func playlistItems(actions: PlaylistActions, tracks: [Music]) -> [AlbumMenuEntry] {
        let playlists = actions.playlists.map { playlist in
            AlbumMenuEntry(title: playlist.name) { actions.onAdd(tracks, playlist) }
        }
        let newPlaylist = AlbumMenuEntry(title: "New Playlist…") { actions.onNew(tracks) }
        return playlists + (playlists.isEmpty ? [] : [.divider()]) + [newPlaylist]
    }
}

@MainActor
final class AlbumMenuPresentationState {
    static let shared = AlbumMenuPresentationState()
    var isOpen = false
    private var dismissalTimestamp: TimeInterval?

    func closeAfterDismissal(at timestamp: TimeInterval? = nil) {
        dismissalTimestamp = timestamp ?? ProcessInfo.processInfo.systemUptime
        DispatchQueue.main.async {
            self.isOpen = false
        }
    }

    func shouldSuppressEscape(eventTimestamp: TimeInterval? = nil) -> Bool {
        if isOpen { return true }
        let timestamp = eventTimestamp ?? ProcessInfo.processInfo.systemUptime
        defer { dismissalTimestamp = nil }
        guard let dismissalTimestamp else { return false }
        return timestamp <= dismissalTimestamp
    }
}

@MainActor
@discardableResult
func restoreAppKitFocus(in window: NSWindow?, matching rectInContent: NSRect) -> Bool {
    guard let window, let content = window.contentView else { return false }
    window.recalculateKeyViewLoop()
    func find(_ view: NSView) -> NSView? {
        if view.acceptsFirstResponder, !view.isHiddenOrHasHiddenAncestor {
            let f = view.convert(view.bounds, to: content)
            if abs(f.minX - rectInContent.minX) <= 0.5,
               abs(f.minY - rectInContent.minY) <= 0.5,
               abs(f.width - rectInContent.width) <= 0.5,
               abs(f.height - rectInContent.height) <= 0.5 {
                return view
            }
        }
        for subview in view.subviews {
            if let match = find(subview) { return match }
        }
        return nil
    }
    guard let target = find(content) else { return false }
    if window.firstResponder !== target { window.makeFirstResponder(target) }
    return window.firstResponder === target
}

@MainActor
func retryAppKitFocusRestore(anchorView: NSView, maxAttempts: Int = 40) async {
    for attempt in 0..<maxAttempts {
        if Task.isCancelled { return }
        guard let window = anchorView.window else { return }
        let rect = anchorView.convert(anchorView.bounds, to: window.contentView)
        if restoreAppKitFocus(in: window, matching: rect) { return }
        if attempt + 1 < maxAttempts {
            try? await Task.sleep(for: .milliseconds(25))
        }
    }
}

private final class AlbumMenuCloseDelegate: NSObject, NSMenuDelegate {
    var onDismiss: () -> Void = {}

    func menuDidClose(_ menu: NSMenu) {
        MainActor.assumeIsolated {
            AlbumMenuPresentationState.shared.closeAfterDismissal()
            let externalClick = [NSEvent.EventType.leftMouseDown, .rightMouseDown, .otherMouseDown]
                .contains(NSApp.currentEvent?.type ?? .leftMouseUp)
            if !externalClick { onDismiss() }
        }
    }
}

@MainActor
final class AlbumMenuAnchor {
    fileprivate weak var view: NSView?
    private var targets: [AlbumMenuTarget] = []
    private let delegate = AlbumMenuCloseDelegate()
    private var dismissHandler: (() -> Void)?

    init() {
        delegate.onDismiss = { [weak self] in
            guard let self else { return }
            let handler = dismissHandler
            dismissHandler = nil
            handler?()
        }
    }

    func present(
        title: String,
        entries: [AlbumMenuEntry],
        at location: NSPoint? = nil,
        in targetView: NSView? = nil,
        onDismiss: (() -> Void)? = nil
    ) {
        guard let anchorView = targetView ?? view else { return }
        targets = []
        dismissHandler = onDismiss
        let menu = makeMenu(title: title, entries: entries)
        menu.appearance = NSAppearance(named: .darkAqua)
        menu.delegate = delegate
        AlbumMenuPresentationState.shared.isOpen = true
        let point = location ?? NSPoint(x: 0, y: -4)
        menu.popUp(positioning: menu.items.first, at: point, in: anchorView)
    }

    private func makeMenu(title: String, entries: [AlbumMenuEntry]) -> NSMenu {
        let menu = NSMenu(title: title)
        if entries.contains(where: { !$0.isEnabled }) { menu.autoenablesItems = false }
        for entry in entries {
            if entry.isDivider {
                menu.addItem(.separator())
                continue
            }
            let item = NSMenuItem(title: entry.title, action: nil, keyEquivalent: "")
            item.isEnabled = entry.isEnabled
            if let action = entry.action {
                let target = AlbumMenuTarget(action: action)
                targets.append(target)
                item.target = target
                item.action = #selector(AlbumMenuTarget.invoke)
            }
            if !entry.children.isEmpty {
                item.submenu = makeMenu(title: entry.title, entries: entry.children)
            }
            menu.addItem(item)
        }
        return menu
    }
}

private final class AlbumMenuTarget: NSObject {
    let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action
    }

    @objc func invoke() {
        action()
    }
}

private final class AlbumMenuAnchorNSView: NSView {
    var onReady: () -> Void = {}
    var handledFocusRequest: UInt = 0

    var isReadyForFocus: Bool {
        guard window != nil, !isHiddenOrHasHiddenAncestor,
              bounds.width > 0, bounds.height > 0 else { return false }
        let visible = visibleRect.intersection(bounds)
        return !visible.isNull && visible.width > 0 && visible.height > 0
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        notifyReady()
    }

    override func layout() {
        super.layout()
        notifyReady()
    }

    func notifyReady() {
        guard isReadyForFocus else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, isReadyForFocus else { return }
            onReady()
        }
    }
}

private struct AlbumMenuAnchorView: NSViewRepresentable {
    let anchor: AlbumMenuAnchor
    var onReady: () -> Void = {}

    func makeNSView(context: Context) -> NSView {
        let view = AlbumMenuAnchorNSView()
        view.onReady = onReady
        anchor.view = view
        view.notifyReady()
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        anchor.view = nsView
        (nsView as? AlbumMenuAnchorNSView)?.onReady = onReady
        (nsView as? AlbumMenuAnchorNSView)?.notifyReady()
    }
}

struct AlbumSquareButton: View {
    let systemName: String
    let label: String
    let accessibilityID: String
    let size: CGFloat
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: AlbumDetailActionLayout.iconSize, weight: .regular))
                .foregroundColor(hovering ? ResonantColors.OnArt.v100 : ResonantColors.OnArt.v72)
                .frame(width: size, height: size)
                .background(hovering ? ResonantColors.OnArt.v05 : .clear)
                .overlay(Rectangle().strokeBorder(ResonantColors.OnArt.v40, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .resonantFocusable()
        .resonantKeyboardActivation(action: action)
        .accessibilityLabel(label)
        .accessibilityIdentifier(accessibilityID)
        .help(label)
    }
}

struct AlbumActionMenu: View {
    let systemName: String
    let label: String
    let accessibilityID: String
    let size: CGFloat
    let entries: [AlbumMenuEntry]

    @State private var anchor = AlbumMenuAnchor()

    var body: some View {
        AlbumSquareButton(
            systemName: systemName,
            label: label,
            accessibilityID: accessibilityID,
            size: size,
            action: openMenu
        )
        .background(AlbumMenuAnchorView(anchor: anchor))
    }

    private func openMenu() {
        if NSApp.currentEvent?.type == .keyDown {
            DispatchQueue.main.async { anchor.present(title: label, entries: entries) }
        } else {
            anchor.present(title: label, entries: entries)
        }
    }
}

struct AlbumTextMenu: View {
    let title: String
    let accessibilityLabel: String
    let accessibilityID: String
    let fontSize: CGFloat
    let width: CGFloat
    let height: CGFloat
    let entries: [AlbumMenuEntry]
    let rowFocused: Bool
    var focusRequest: UInt = 0
    var onFocusChange: (Bool) -> Void = { _ in }
    var onRowMenu: (() -> Void)? = nil

    @State private var anchor = AlbumMenuAnchor()
    @State private var hovering = false
    @FocusState private var focused: Bool

    var body: some View {
        Button(title, action: openMenu)
            .buttonStyle(.plain)
            .font(ResonantFont.display(fontSize, weight: .regular))
            .foregroundColor(hovering ? ResonantColors.ink : CollectionTrackRowLayout.secondaryColor.color)
            .frame(width: width, height: height)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .background(AlbumMenuAnchorView(anchor: anchor, onReady: restoreFocusAfterMount))
            .background(AlbumTextMenuKeyMonitor(
                rowFocused: rowFocused || focused,
                action: focused || !rowFocused ? openMenu : (onRowMenu ?? openMenu)))
            .resonantFocusable(focused: $focused)
            .resonantKeyboardActivation(action: openMenu)
            .onAppear {
                if focusRequest > 0 { restoreFocusAfterMount() }
            }
            .onChange(of: focusRequest) { _, request in
                if request > 0 { restoreFocusAfterMount() }
            }
            .onChange(of: focused) { _, value in onFocusChange(value) }
            .accessibilityLabel(accessibilityLabel)
            .accessibilityIdentifier(accessibilityID)
            .help("\(accessibilityLabel) (Shift+F10)")
    }

    private func restoreFocusAfterMount() {
        guard focusRequest > 0,
              let view = anchor.view as? AlbumMenuAnchorNSView,
              view.isReadyForFocus, view.handledFocusRequest != focusRequest else { return }
        view.handledFocusRequest = focusRequest
        focused = true
        Task { @MainActor in
            await retryAppKitFocusRestore(anchorView: view)
        }
    }

    private func restoreOptionsFocus() {
        focused = true
        guard let view = anchor.view else { return }
        Task { @MainActor in
            await retryAppKitFocusRestore(anchorView: view)
        }
    }

    private func openMenu() {
        focused = true
        if NSApp.currentEvent?.type == .keyDown {
            DispatchQueue.main.async { presentOptionsMenu() }
        } else {
            presentOptionsMenu()
        }
    }

    private func presentOptionsMenu() {
        anchor.present(title: title, entries: entries, onDismiss: restoreOptionsFocus)
    }
}

private struct AlbumTextMenuKeyMonitor: NSViewRepresentable {
    let rowFocused: Bool
    let action: () -> Void

    final class Coordinator {
        var monitor: Any?
        weak var view: NSView?
        var rowFocused = false
        var action: (() -> Void)?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.view = view
        context.coordinator.rowFocused = rowFocused
        context.coordinator.action = action
        install(context.coordinator)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.view = view
        context.coordinator.rowFocused = rowFocused
        context.coordinator.action = action
    }

    private func install(_ coordinator: Coordinator) {
        coordinator.monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard coordinator.rowFocused,
                  event.keyCode == 109,
                  event.modifierFlags.contains(.shift),
                  let window = coordinator.view?.window,
                  event.window == window else { return event }
            MainActor.assumeIsolated { coordinator.action?() }
            return nil
        }
    }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        if let monitor = coordinator.monitor { NSEvent.removeMonitor(monitor) }
    }
}

struct AlbumFocusRestoreAnchorView: NSViewRepresentable {
    let request: UInt
    var onFocused: () -> Void = {}

    final class Coordinator {
        var lastRequest: UInt = 0
        var task: Task<Void, Never>?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.lastRequest = request
        if request > 0 { start(view, context.coordinator) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        guard context.coordinator.lastRequest != request else { return }
        context.coordinator.lastRequest = request
        if request > 0 { start(nsView, context.coordinator) }
    }

    private func start(_ view: NSView, _ coordinator: Coordinator) {
        coordinator.task?.cancel()
        coordinator.task = Task { @MainActor in
            for _ in 0..<40 {
                if Task.isCancelled { return }
                if view.window != nil {
                    let rect = view.convert(view.bounds, to: view.window?.contentView)
                    if restoreAppKitFocus(in: view.window, matching: rect) {
                        onFocused()
                        return
                    }
                }
                try? await Task.sleep(for: .milliseconds(25))
            }
        }
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.task?.cancel()
    }
}
