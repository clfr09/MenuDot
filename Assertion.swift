import Foundation

/// Hides apps' menu bar icons on macOS 27.2 through MenuBarAgent's assessment mode
/// (MenuBarClientCore: MBAssessmentModeConfiguration, MBAssessmentModeAssertion). While an
/// assertion is live, only the listed bundle ids keep their icons. Live assertions combine as
/// a union of allowlists, so a change activates the new one before releasing the old one and
/// an app hidden in both stays hidden throughout.
///
/// Ported from Ice pull request #995 (MenuBarAssessmentAssertion27.swift and
/// ConcealmentController27.swift), itself adapted from Barometer and Thaw; all GPL-3.0.
///
/// Measured on 27.2.1: MenuBarAgent ignores ad hoc signed apps in the allowlist, so MenuDot's
/// own dot goes with the hidden icons while an assertion is live. A crashed holder's assertion
/// is released by MenuBarAgent when its connection drops.
@MainActor
final class Concealer {
    private static let configure = NSSelectorFromString("initWithAllowedSystemItems:allowedBundleIdentifiers:")
    private static let activate = NSSelectorFromString("activateWithConfiguration:completionHandler:")
    private static let invalidate = NSSelectorFromString("invalidate")
    /// System items (battery, clock, Wi-Fi, Control Centre...) are numbered; keep them all.
    private static let systemItems = (0...63).map { NSNumber(value: $0) } as NSArray

    private let configurationClass: NSObject.Type
    private let assertionClass: NSObject.Type
    private var live: NSObject?
    /// The allowlist asked for last; nil when nothing is hidden.
    private var wanted: [String]?
    private var generation = 0

    /// nil when this macOS has no assessment mode (macOS 26), so the caller uses the switches.
    static func make() -> Concealer? {
        guard dlopen("/System/Library/PrivateFrameworks/MenuBarClientCore.framework/MenuBarClientCore", RTLD_NOW) != nil,
              let c = NSClassFromString("MBAssessmentModeConfiguration") as? NSObject.Type,
              let a = NSClassFromString("MBAssessmentModeAssertion") as? NSObject.Type,
              c.instancesRespond(to: configure), a.instancesRespond(to: activate), a.instancesRespond(to: invalidate)
        else { return nil }
        return Concealer(configurationClass: c, assertionClass: a)
    }

    private init(configurationClass: NSObject.Type, assertionClass: NSObject.Type) {
        self.configurationClass = configurationClass
        self.assertionClass = assertionClass
    }

    /// Keep only these bundle ids' icons on the bar; nil shows everything.
    func apply(allowing allow: [String]?) {
        guard allow != wanted else { return }
        wanted = allow
        generation += 1
        guard let allow else { releaseAll(); return }
        let g = generation
        guard let conf = (configurationClass.perform(NSSelectorFromString("alloc"))?.takeUnretainedValue() as AnyObject?)?
                .perform(Self.configure, with: Self.systemItems, with: allow as NSArray)?.takeUnretainedValue() else { return }
        let next = assertionClass.init()
        let done: @convention(block) (Any?) -> Void = { error in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    // A newer change or a release came in meanwhile: this one is not wanted.
                    if error != nil || g != self.generation {
                        _ = next.perform(Self.invalidate)
                        if error != nil, g == self.generation { self.wanted = nil }
                        return
                    }
                    let old = self.live
                    self.live = next
                    _ = old?.perform(Self.invalidate)
                }
            }
        }
        _ = next.perform(Self.activate, with: conf, with: done)
    }

    /// Show every icon again.
    func releaseAll() {
        generation += 1
        wanted = nil
        _ = live?.perform(Self.invalidate)
        live = nil
    }
}
