import AppKit
import Foundation

let args = CommandLine.arguments
let method = args.count > 1 ? args[1] : "sendEvent"

final class Delegate: NSObject, NSMenuDelegate {
    var onClose: (() -> Void)?
    var onHighlight: ((Int) -> Void)?
    func menuDidClose(_ menu: NSMenu) { onClose?() }
    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
        guard let item else { return }
        onHighlight?(menu.index(of: item))
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let win = NSWindow(contentRect: NSRect(x: 80, y: 120, width: 420, height: 260), styleMask: [.titled], backing: .buffered, defer: false)
let content = NSView(frame: NSRect(x: 0, y: 0, width: 420, height: 260))
win.contentView = content
win.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps: true)
RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.15))

let t0 = ProcessInfo.processInfo.systemUptime
var closeAt: TimeInterval?
var highlightIndices: [Int] = []
var monitorKeys: [String] = []
let d = Delegate()
d.onClose = { closeAt = ProcessInfo.processInfo.systemUptime - t0 }
d.onHighlight = { highlightIndices.append($0) }

let menu = NSMenu(title: "Probe")
menu.delegate = d
for name in ["Alpha", "Beta", "Gamma"] { menu.addItem(NSMenuItem(title: name, action: nil, keyEquivalent: "")) }

let monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { ev in
    monitorKeys.append("\(ev.type == .keyDown ? "down" : "up"):\(ev.keyCode)")
    return ev
}

var watchdogClosed = false
func makeEsc(down: Bool) -> NSEvent {
    NSEvent.keyEvent(
        with: down ? .keyDown : .keyUp,
        location: NSPoint(x: 10, y: 10),
        modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: win.windowNumber,
        context: nil,
        characters: "\u{1b}",
        charactersIgnoringModifiers: "\u{1b}",
        isARepeat: false,
        keyCode: 53
    )!
}

let openTimer = Timer(timeInterval: 0.25, repeats: false) { _ in
    switch method {
    case "sendEvent":
        // Old approach: direct NSApp.sendEvent bypasses the menu tracking loop's event queue.
        app.sendEvent(makeEsc(down: true))
    case "postEvent":
        app.postEvent(makeEsc(down: true), atStart: false)
        app.postEvent(makeEsc(down: false), atStart: false)
    default:
        break
    }
}
RunLoop.main.add(openTimer, forMode: .common)

let watchdog = Timer(timeInterval: 0.6, repeats: false) { _ in
    watchdogClosed = true
    menu.cancelTracking()
}
RunLoop.main.add(watchdog, forMode: .common)

let popUpResult = menu.popUp(positioning: menu.items.first, at: NSPoint(x: 20, y: 20), in: content)
watchdog.invalidate()
if let monitor { NSEvent.removeMonitor(monitor) }
let total = ProcessInfo.processInfo.systemUptime - t0
print(String(
    format: "PROBE method=%@ closedBeforeWatchdog=%d closedByWatchdogFallback=%d closeAt=%.3f popUpSelected=%d highlights=%@ monitor=%@ active=%d",
    method, closeAt != nil ? 1 : 0, watchdogClosed ? 1 : 0,
    closeAt ?? -1, popUpResult ? 1 : 0,
    highlightIndices.map(String.init).joined(separator: ","),
    monitorKeys.joined(separator: ","),
    app.isActive ? 1 : 0
))
win.close()
exit(0)
