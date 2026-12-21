import Cocoa
let pid=Int32(CommandLine.arguments[1])!
let src=CGEventSource(stateID:.privateState)
for arg in CommandLine.arguments.dropFirst(2) {
 if arg.hasPrefix("wait"){usleep(UInt32(arg.dropFirst(4))!*1000);continue}
 let key=CGKeyCode(arg)!
 for down in [true,false] {
 let e=CGEvent(keyboardEventSource:src,virtualKey:key,keyDown:down)!
 e.flags = key==109 ? [.maskShift,.maskSecondaryFn] : []
 e.postToPid(pid)
 usleep(35000)
 }
}
