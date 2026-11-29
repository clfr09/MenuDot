import CoreGraphics
import Foundation

// Posts one scroll-wheel event with the pointer on the menu bar, then puts the pointer back.
// Used to test MenuDot's scroll-to-reveal without touching the trackpad.
// Usage: scroll-probe down|up   (needs Accessibility for the calling terminal)
let down = CommandLine.arguments.dropFirst().first != "up"
let saved = CGEvent(source: nil)?.location ?? .zero
let bounds = CGDisplayBounds(CGMainDisplayID())
let target = CGPoint(x: bounds.maxX - 400, y: bounds.minY + 5)
CGWarpMouseCursorPosition(target)
usleep(100_000)
// natural scrolling off: negative wheel1 is down
let e = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: down ? -5 : 5, wheel2: 0, wheel3: 0)
e?.location = target
e?.post(tap: .cghidEventTap)
usleep(300_000)
CGWarpMouseCursorPosition(saved)
print("posted scroll", down ? "down" : "up", "at", target)
