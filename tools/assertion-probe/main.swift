import AppKit

// Probe for MenuBarAgent's assessment-mode assertion (macOS 27). Hides one app's menu bar
// items for a few seconds, then releases them. Must run from a signed .app bundle.
// Usage: AssertionProbe.app/Contents/MacOS/AssertionProbe <bundle id to hide> [seconds]
let args = CommandLine.arguments
guard args.count > 1 else { print("usage: probe <bundle id> [seconds]"); exit(2) }
let hide = args[1]
let seconds = args.count > 2 ? Double(args[2]) ?? 4 : 4

_ = NSApplication.shared
guard dlopen("/System/Library/PrivateFrameworks/MenuBarClientCore.framework/MenuBarClientCore", RTLD_NOW) != nil,
      let confClass = NSClassFromString("MBAssessmentModeConfiguration") as? NSObject.Type,
      let assertClass = NSClassFromString("MBAssessmentModeAssertion") as? NSObject.Type else {
    print("MenuBarClientCore classes missing"); exit(1)
}
let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
let allow = running.subtracting([hide]).sorted()
let system = (0...63).map { NSNumber(value: $0) } as NSArray
let conf = (confClass.perform(NSSelectorFromString("alloc")).takeUnretainedValue() as AnyObject)
    .perform(NSSelectorFromString("initWithAllowedSystemItems:allowedBundleIdentifiers:"), with: system, with: allow as NSArray)!
    .takeUnretainedValue()
let assertion = assertClass.init()
print("bundle:", Bundle.main.bundleIdentifier ?? "nil", "allow count:", allow.count, "hiding:", hide)
let done: @convention(block) (Any?) -> Void = { err in
    print(Date(), "activate completion, error:", err.map { String(describing: $0) } ?? "none")
}
_ = assertion.perform(NSSelectorFromString("activateWithConfiguration:completionHandler:"), with: conf, with: done)
DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
    _ = assertion.perform(NSSelectorFromString("invalidate"))
    print(Date(), "invalidated")
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { exit(0) }
}
RunLoop.main.run()
