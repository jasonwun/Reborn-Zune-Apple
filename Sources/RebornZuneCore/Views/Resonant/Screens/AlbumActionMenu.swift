import AppKit
import SwiftUI

struct AlbumMenuEntry {
    let title: String
    let action: (() -> Void)?
    let children: [AlbumMenuEntry]
    let isDivider: Bool

    init(title: String, action: (() -> Void)? = nil, children: [AlbumMenuEntry] = []) {
        self.title = title
        self.action = action
        self.children = children
        self.isDivider = false
    }

    private init() {
        self.title = ""
        self.action = nil
        self.children = []
        self.isDivider = true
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
        let timestamp = eventTimestamp ?? NSApp?.currentEvent?.timestamp ?? ProcessInfo.processInfo.systemUptime
        defer { dismissalTimestamp = nil }
        guard let dismissalTimestamp else { return false }
        return timestamp >= dismissalTimestamp && timestamp - dismissalTimestamp <= 0.5
    }
}

private final class AlbumMenuCloseDelegate: NSObject, NSMenuDelegate {
    func menuDidClose(_ menu: NSMenu) {
        MainActor.assumeIsolated {
            AlbumMenuPresentationState.shared.closeAfterDismissal()
        }
    }
}

@MainActor
private final class AlbumMenuAnchor {
    weak var view: NSView?
    var targets: [AlbumMenuTarget] = []
    let delegate = AlbumMenuCloseDelegate()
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

private struct AlbumMenuAnchorView: NSViewRepresentable {
    let anchor: AlbumMenuAnchor

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        anchor.view = view
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        anchor.view = nsView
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
            DispatchQueue.main.async { presentMenu() }
        } else {
            presentMenu()
        }
    }

    private func presentMenu() {
        guard let view = anchor.view else { return }
        anchor.targets = []
        let menu = makeMenu(title: label, entries: entries)
        menu.appearance = NSAppearance(named: .darkAqua)
        menu.delegate = anchor.delegate
        AlbumMenuPresentationState.shared.isOpen = true
        menu.popUp(positioning: menu.items.first, at: NSPoint(x: 0, y: -4), in: view)
    }

    private func makeMenu(title: String, entries: [AlbumMenuEntry]) -> NSMenu {
        let menu = NSMenu(title: title)
        for entry in entries {
            if entry.isDivider {
                menu.addItem(.separator())
                continue
            }
            let item = NSMenuItem(title: entry.title, action: nil, keyEquivalent: "")
            if let action = entry.action {
                let target = AlbumMenuTarget(action: action)
                anchor.targets.append(target)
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
