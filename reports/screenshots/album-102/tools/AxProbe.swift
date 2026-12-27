import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

struct CGPointBox: Codable { let x: Double; let y: Double }
struct CGSizeBox: Codable { let w: Double; let h: Double }

func axAny(_ el: AXUIElement, _ attr: String) -> AnyObject? {
    var out: AnyObject?
    let err = AXUIElementCopyAttributeValue(el, attr as CFString, &out)
    return err == .success ? out : nil
}

func axStr(_ el: AXUIElement, _ attr: String) -> String? {
    if let s = axAny(el, attr) as? String { return s }
    if let n = axAny(el, attr) as? NSNumber { return n.stringValue }
    return nil
}

func axBool(_ el: AXUIElement, _ attr: String) -> Bool? {
    (axAny(el, attr) as? NSNumber)?.boolValue
}

func axNum(_ el: AXUIElement, _ attr: String) -> Double? {
    (axAny(el, attr) as? NSNumber)?.doubleValue
}

func axChildren(_ el: AXUIElement) -> [AXUIElement] {
    guard let arr = axAny(el, "AXChildren") as? [AnyObject] else { return [] }
    return arr.map { $0 as! AXUIElement }
}

func axPoint(_ el: AXUIElement, _ attr: String) -> CGPoint? {
    guard let v = axAny(el, attr) else { return nil }
    let value = v as! AXValue
    guard AXValueGetType(value) == .cgPoint else { return nil }
    var p = CGPoint.zero
    return AXValueGetValue(value, .cgPoint, &p) ? p : nil
}

func axSize(_ el: AXUIElement, _ attr: String) -> CGSize? {
    guard let v = axAny(el, attr) else { return nil }
    let value = v as! AXValue
    guard AXValueGetType(value) == .cgSize else { return nil }
    var s = CGSize.zero
    return AXValueGetValue(value, .cgSize, &s) ? s : nil
}

func printJSON(_ obj: Any) {
    let data = try! JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys])
    FileHandle.standardOutput.write(data)
    FileHandle.standardOutput.write(Data([10]))
}

func fail(_ msg: String) -> Never {
    FileHandle.standardError.write((msg + "\n").data(using: .utf8)!)
    exit(2)
}

func frontmostDict() -> [String: Any] {
    guard let app = NSWorkspace.shared.frontmostApplication else { return [:] }
    return [
        "pid": Int(app.processIdentifier),
        "bundleId": app.bundleIdentifier ?? "",
        "name": app.localizedName ?? "",
    ]
}

func findById(_ root: AXUIElement, _ id: String, maxNodes: Int = 6000) -> AXUIElement? {
    var count = 0
    var stack: [AXUIElement] = [root]
    while let el = stack.popLast() {
        count += 1
        if count > maxNodes { return nil }
        if axStr(el, "AXIdentifier") == id { return el }
        let kids = axChildren(el)
        stack.append(contentsOf: kids.reversed())
    }
    return nil
}

func findMenuItemsByTitle(_ root: AXUIElement, _ title: String) -> [AXUIElement] {
    var out: [AXUIElement] = []
    var stack: [AXUIElement] = [root]
    var count = 0
    while let el = stack.popLast() {
        count += 1
        if count > 6000 { break }
        if axStr(el, "AXRole") == "AXMenuItem", axStr(el, "AXTitle") == title {
            out.append(el)
        }
        stack.append(contentsOf: axChildren(el).reversed())
    }
    return out
}

func appWindows(_ app: AXUIElement) -> [AXUIElement] {
    (axAny(app, "AXWindows") as? [AnyObject] ?? []).map { $0 as! AXUIElement }
}

func mainWindow(_ app: AXUIElement) -> AXUIElement? {
    var best: AXUIElement? = nil
    var bestArea: CGFloat = 0
    let wins = appWindows(app)
    for w in wins {
        let sz = axSize(w, "AXSize") ?? .zero
        let area = sz.width * sz.height
        if area > bestArea {
            bestArea = area
            best = w
        }
    }
    return best
}

func elementSummary(_ el: AXUIElement) -> [String: Any] {
    var d: [String: Any] = [
        "role": axStr(el, "AXRole") ?? "",
        "id": axStr(el, "AXIdentifier") ?? "",
        "title": axStr(el, "AXTitle") ?? "",
        "help": axStr(el, "AXHelp") ?? "",
        "desc": axStr(el, "AXDescription") ?? "",
        "enabled": axBool(el, "AXEnabled") ?? true,
        "focused": axBool(el, "AXFocused") ?? false,
        "selected": axBool(el, "AXSelected") ?? false,
    ]
    if let v = axStr(el, "AXValue") { d["value"] = v }
    if let num = axNum(el, "AXValue") { d["numericValue"] = num }
    if let p = axPoint(el, "AXPosition"), let s = axSize(el, "AXSize") {
        d["pos"] = [Double(p.x), Double(p.y)]
        d["size"] = [Double(s.width), Double(s.height)]
    }
    return d
}

func snapshot(_ pid: Int32) -> [String: Any] {
    let app = AXUIElementCreateApplication(pid)
    var elements: [[String: Any]] = []
    var menus: [[[String: Any]]] = []
    var menuFrames: [[Double]] = []
    var menuFocusedTitles: [String] = []
    var visited = 0
    let queue: [(AXUIElement, Int)] = [(app, 0)]
    var stack = queue
    while let (el, depth) = stack.popLast() {
        visited += 1
        if visited > 4500 || depth > 60 { continue }
        let role = axStr(el, "AXRole") ?? ""
        if role == "AXMenu" {
            var items: [[String: Any]] = []
            for child in axChildren(el) {
                let cr = axStr(child, "AXRole") ?? ""
                if cr == "AXMenuItem" {
                    let d = elementSummary(child)
                    items.append(d)
                    if (d["focused"] as? Bool) == true || (d["selected"] as? Bool) == true {
                        if let t = d["title"] as? String, !t.isEmpty { menuFocusedTitles.append(t) }
                    }
                }
            }
            menus.append(items)
            let mp = axPoint(el, "AXPosition") ?? .zero
            let ms = axSize(el, "AXSize") ?? .zero
            menuFrames.append([Double(mp.x), Double(mp.y), Double(ms.width), Double(ms.height)])
            continue
        }
        let id = axStr(el, "AXIdentifier") ?? ""
        let roleStr = role
        if !id.isEmpty || roleStr == "AXButton" || roleStr == "AXStaticText" || roleStr == "AXScrollBar" || roleStr == "AXSlider" || roleStr == "AXCheckBox" {
            elements.append(elementSummary(el))
        }
        if roleStr != "AXScrollBar" {
            stack.append(contentsOf: axChildren(el).map { ($0, depth + 1) }.reversed())
        }
    }

    var focusedDict: [String: Any] = [:]
    if let f = axAny(app, "AXFocusedUIElement") {
        focusedDict = elementSummary(f as! AXUIElement)
    }

    var winDict: [String: Any] = [:]
    if let w = mainWindow(app) {
        winDict["title"] = axStr(w, "AXTitle") ?? ""
        if let p = axPoint(w, "AXPosition") { winDict["pos"] = [Double(p.x), Double(p.y)] }
        if let s = axSize(w, "AXSize") { winDict["size"] = [Double(s.width), Double(s.height)] }
    }

    var windowNumber: Int? = nil
    if let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] {
        var bestArea: CGFloat = 0
        for info in list {
            guard let owner = info[kCGWindowOwnerPID as String] as? Int, Int32(owner) == pid else { continue }
            guard (info[kCGWindowLayer as String] as? Int ?? 1) == 0 else { continue }
            let boundsDict = info[kCGWindowBounds as String] as? [String: CGFloat]
            let area = (boundsDict?["Width"] ?? 0) * (boundsDict?["Height"] ?? 0)
            if area > bestArea, let num = info[kCGWindowNumber as String] as? Int {
                bestArea = area
                windowNumber = num
            }
        }
    }

    return [
        "pid": Int(pid),
        "frontmost": frontmostDict(),
        "window": winDict,
        "windowNumber": windowNumber as Any? ?? NSNull(),
        "appFocused": focusedDict,
        "elements": elements,
        "menus": menus,
        "menuFrames": menuFrames,
        "menuOpen": menuFrames.contains(where: { f in f[2] > 40 && f[3] > 40 }),
        "menuItemTitles": menus.first?.compactMap { $0["title"] as? String } ?? [],
        "menuFocusedTitles": menuFocusedTitles,
        "nodeCount": visited,
    ]
}

let args = CommandLine.arguments
guard args.count >= 2 else { fail("usage: AxProbe <command> [args]") }
let cmd = args[1]

switch cmd {
case "frontmost":
    printJSON(frontmostDict())
case "activate":
    guard args.count >= 3, let pid = Int32(args[2]) else { fail("bad pid") }
    guard let app = NSRunningApplication(processIdentifier: pid) else {
        printJSON(["ok": false, "found": false])
        exit(0)
    }
    let ok = app.activate(options: [.activateAllWindows])
    printJSON(["ok": ok, "found": true])
case "raise-window":
    guard args.count >= 3, let pid = Int32(args[2]) else { fail("bad pid") }
    let app = AXUIElementCreateApplication(pid)
    var ok = false
    if let w = mainWindow(app) {
        AXUIElementPerformAction(w, kAXRaiseAction as CFString)
        ok = true
    }
    printJSON(["ok": ok])
case "snapshot":
    guard args.count >= 3, let pid = Int32(args[2]) else { fail("bad pid") }
    printJSON(snapshot(pid))
case "press":
    guard args.count >= 4, let pid = Int32(args[2]) else { fail("usage: press <pid> <identifier>") }
    let app = AXUIElementCreateApplication(pid)
    guard let el = findById(app, args[3]) else { printJSON(["ok": false, "found": false]); exit(0) }
    let err = AXUIElementPerformAction(el, kAXPressAction as CFString)
    printJSON(["ok": err == .success, "found": true])
case "focus-id":
    guard args.count >= 4, let pid = Int32(args[2]) else { fail("usage: focus-id <pid> <identifier>") }
    let app = AXUIElementCreateApplication(pid)
    guard let el = findById(app, args[3]) else { printJSON(["ok": false, "found": false]); exit(0) }
    let err = AXUIElementSetAttributeValue(el, kAXFocusedAttribute as CFString, kCFBooleanTrue)
    printJSON(["ok": err == .success, "found": true])
case "press-menu-item":
    guard args.count >= 4, let pid = Int32(args[2]) else { fail("usage: press-menu-item <pid> <title>") }
    let app = AXUIElementCreateApplication(pid)
    let items = findMenuItemsByTitle(app, args[3])
    guard let el = items.first else { printJSON(["ok": false, "found": false]); exit(0) }
    let err = AXUIElementPerformAction(el, kAXPressAction as CFString)
    printJSON(["ok": err == .success, "found": true])
case "set-size":
    guard args.count >= 5, let pid = Int32(args[2]), let w = Double(args[3]), let h = Double(args[4]) else { fail("usage: set-size <pid> <w> <h>") }
    let app = AXUIElementCreateApplication(pid)
    guard let win = mainWindow(app) else { fail("no AXWindow") }
    var sz = CGSize(width: w, height: h)
    guard let axv = AXValueCreate(.cgSize, &sz) else { fail("AXValueCreate failed") }
    AXUIElementPerformAction(win, kAXRaiseAction as CFString)
    let err = AXUIElementSetAttributeValue(win, kAXSizeAttribute as CFString, axv)
    var back = CGSize.zero
    if let s = axSize(win, "AXSize") { back = s }
    printJSON(["ok": err == .success, "size": [Double(back.width), Double(back.height)]])
case "pkey-down", "pkey-up", "pkey":
    guard args.count >= 5, let pid = Int32(args[2]), let vk = UInt16(args[3]), let flagsRaw = UInt64(args[4]) else { fail("usage: pkey <pid> <vk> <flagsRaw>") }
    let src = CGEventSource(stateID: .hidSystemState)
    let flags = CGEventFlags(rawValue: flagsRaw)
    func postPKey(_ down: Bool) {
        guard let ev = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(vk), keyDown: down) else { fail("CGEvent pkey create failed") }
        ev.flags = flags
        ev.postToPid(pid_t(pid))
    }
    if cmd == "pkey-down" || cmd == "pkey" { postPKey(true) }
    if cmd == "pkey" { usleep(12_000) }
    if cmd == "pkey-up" || cmd == "pkey" { postPKey(false) }
    printJSON(["ok": true])
case "key-down", "key-up", "key":
    guard args.count >= 4, let vk = UInt16(args[2]), let flagsRaw = UInt64(args[3]) else { fail("usage: key <vk> <flagsRaw>") }
    let src = CGEventSource(stateID: .hidSystemState)
    let flags = CGEventFlags(rawValue: flagsRaw)
    func postKey(_ down: Bool) {
        guard let ev = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(vk), keyDown: down) else { fail("CGEvent key create failed") }
        ev.flags = flags
        ev.post(tap: .cghidEventTap)
    }
    if cmd == "key-down" || cmd == "key" { postKey(true) }
    if cmd == "key" { usleep(12_000) }
    if cmd == "key-up" || cmd == "key" { postKey(false) }
    printJSON(["ok": true])
case "mouse":
    guard args.count >= 5, let x = Double(args[1 + 1]) else { fail("usage: mouse <x> <y> <left|right> [clickCount] [flagsRaw]") }
    let y = Double(args[3]) ?? 0
    let buttonName = args[4]
    let count = args.count > 5 ? (Int(args[5]) ?? 1) : 1
    let flagsRaw = args.count > 6 ? (UInt64(args[6]) ?? 0) : 0
    let isRight = buttonName == "right"
    let btn: CGMouseButton = isRight ? .right : .left
    let src = CGEventSource(stateID: .hidSystemState)
    let pt = CGPoint(x: x, y: y)
    func postMouse(_ type: CGEventType) {
        guard let ev = CGEvent(mouseEventSource: src, mouseType: type, mouseCursorPosition: pt, mouseButton: btn) else { fail("CGEvent mouse create failed") }
        ev.flags = CGEventFlags(rawValue: flagsRaw)
        ev.setIntegerValueField(.mouseEventClickState, value: Int64(count))
        ev.post(tap: .cghidEventTap)
    }
    if let move = CGEvent(mouseEventSource: src, mouseType: .mouseMoved, mouseCursorPosition: pt, mouseButton: .left) {
        move.post(tap: .cghidEventTap)
        usleep(15_000)
    }
    postMouse(isRight ? .rightMouseDown : .leftMouseDown)
    usleep(20_000)
    postMouse(isRight ? .rightMouseUp : .leftMouseUp)
    printJSON(["ok": true])
case "scroll":
    guard args.count >= 4, let x = Double(args[2]), let y = Double(args[3]), let delta = Int32(args.count > 4 ? args[4] : "-600") else { fail("usage: scroll <x> <y> <delta>") }
    let src = CGEventSource(stateID: .hidSystemState)
    guard let ev = CGEvent(scrollWheelEvent2Source: src, units: .pixel, wheelCount: 1, wheel1: delta, wheel2: 0, wheel3: 0) else { fail("scroll create failed") }
    ev.location = CGPoint(x: x, y: y)
    ev.post(tap: .cghidEventTap)
    printJSON(["ok": true])
case "user-input-idle":
    let leftDown = CGEventSource.buttonState(.hidSystemState, button: CGMouseButton.left)
    let rightDown = CGEventSource.buttonState(.hidSystemState, button: CGMouseButton.right)
    let secs = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: UInt32.max)!)
    printJSON(["ok": true, "leftButtonDown": leftDown, "rightButtonDown": rightDown, "secondsSinceLastEventType": secs])
default:
    fail("unknown command \(cmd)")
}
