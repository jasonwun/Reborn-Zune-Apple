import AppKit

let pid = Int32(CommandLine.arguments[1])!
let keyCode = CGKeyCode(UInt16(CommandLine.arguments[2])!)
let source = CGEventSource(stateID: .privateState)
for isDown in [true, false] {
    let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: isDown)!
    event.flags = .maskCommand
    event.postToPid(pid)
}
