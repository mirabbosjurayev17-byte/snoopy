import CoreGraphics
import Foundation

// Development helper: posts a right-Option (or Fn) press/release to test Snoopy's global hotkey.
// Usage: keytest [holdSeconds] [fn]
let hold = CommandLine.arguments.count > 1 ? (Double(CommandLine.arguments[1]) ?? 0.8) : 0.8
let useFn = CommandLine.arguments.count > 2 && CommandLine.arguments[2] == "fn"
let keyCode: CGKeyCode = useFn ? 63 : 61
let downFlags: CGEventFlags = useFn ? .maskSecondaryFn : .maskAlternate

func postFlags(_ down: Bool) {
    guard let event = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: down) else { return }
    event.type = .flagsChanged
    event.flags = down ? downFlags : []
    event.post(tap: .cghidEventTap)
}

postFlags(true)
usleep(UInt32(hold * 1_000_000))
postFlags(false)
