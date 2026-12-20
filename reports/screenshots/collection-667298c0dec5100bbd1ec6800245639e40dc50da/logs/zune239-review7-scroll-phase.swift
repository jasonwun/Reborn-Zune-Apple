import AppKit

let pid = Int32(CommandLine.arguments[1])!
let x = Double(CommandLine.arguments[2])!
let y = Double(CommandLine.arguments[3])! + 33
let delta = Int32(CommandLine.arguments[4])!
let phase = Int64(CommandLine.arguments[5])!
let source = CGEventSource(stateID: .privateState)
let event = CGEvent(
    scrollWheelEvent2Source: source, units: .pixel,
    wheelCount: 2, wheel1: 0, wheel2: delta, wheel3: 0)!
event.location = CGPoint(x: x, y: y)
event.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
event.postToPid(pid)
