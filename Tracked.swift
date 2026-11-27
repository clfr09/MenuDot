import Foundation

/// macOS 27 keeps one "Allow in the Menu Bar" switch per app in the `trackedApplications`
/// preference of the `group.com.apple.controlcenter` container: a binary plist holding a flat
/// array that alternates key, value. Key `{"bundle": {"_0": id}}`, value has `isAllowed`.
/// Ported from Ice PR #995 (TrackedApplications27.swift). Everything but `isAllowed` is passed
/// back untouched.
enum Tracked {
    static func bundleID(ofKey key: Any) -> String? {
        guard let k = key as? [String: Any], k.count == 1,
              let b = k["bundle"] as? [String: Any] else { return nil }
        return b["_0"] as? String
    }

    /// bundle id -> isAllowed, in list order.
    static func states(in array: [Any]) -> [(id: String, allowed: Bool)] {
        var out: [(String, Bool)] = []
        for i in stride(from: 0, to: array.count - 1, by: 2) {
            guard let id = bundleID(ofKey: array[i]),
                  let v = array[i + 1] as? [String: Any],
                  let a = v["isAllowed"] as? Bool else { continue }
            out.append((id, a))
        }
        return out
    }

    /// The array with `isAllowed` set per bundle as given; ids not in `want` are untouched.
    static func setting(_ want: [String: Bool], in array: [Any]) -> (array: [Any], changed: [String]) {
        var result = array
        var changed: [String] = []
        for i in stride(from: 0, to: array.count - 1, by: 2) {
            guard let id = bundleID(ofKey: array[i]), let target = want[id],
                  var v = array[i + 1] as? [String: Any],
                  let cur = v["isAllowed"] as? Bool, cur != target else { continue }
            v["isAllowed"] = target
            result[i + 1] = v
            changed.append(id)
        }
        return (result, changed)
    }

    static func decode(_ d: Data) -> [Any]? {
        try? PropertyListSerialization.propertyList(from: d, format: nil) as? [Any]
    }
    static func encode(_ a: [Any]) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: a, format: .binary, options: 0)
    }
}

/// Reads and writes the switch list through CoreFoundation's container-aware calls. A plain
/// file write is ignored by MenuBarAgent until it restarts (Ice PR #995, measured on 27.0.1).
enum TrackedStore {
    typealias Copy = @convention(c) (CFString, CFString, CFString, CFString, CFString) -> Unmanaged<CFPropertyList>?
    typealias SetV = @convention(c) (CFString, CFPropertyList?, CFString, CFString, CFString, CFString) -> Void
    typealias Sync = @convention(c) (CFString, CFString, CFString, CFString) -> Bool

    private static let fns: (Copy, SetV, Sync)? = {
        guard let h = dlopen("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation", RTLD_NOW),
              let c = dlsym(h, "_CFPreferencesCopyValueWithContainer"),
              let s = dlsym(h, "_CFPreferencesSetValueWithContainer"),
              let y = dlsym(h, "_CFPreferencesSynchronizeWithContainer") else { return nil }
        return (unsafeBitCast(c, to: Copy.self), unsafeBitCast(s, to: SetV.self), unsafeBitCast(y, to: Sync.self))
    }()
    private static let key = "trackedApplications" as CFString
    private static let app = "group.com.apple.controlcenter" as CFString
    private static var container: CFString {
        (NSHomeDirectory() + "/Library/Group Containers/group.com.apple.controlcenter") as CFString
    }

    static func read() -> [Any]? {
        guard let (copy, _, _) = fns,
              let v = copy(key, app, kCFPreferencesCurrentUser, kCFPreferencesAnyHost, container)?.takeRetainedValue(),
              let d = v as? Data else { return nil }
        return Tracked.decode(d)
    }

    @discardableResult
    static func write(_ a: [Any]) -> Bool {
        guard let (_, set, sync) = fns, let d = try? Tracked.encode(a) else { return false }
        set(key, d as CFData, app, kCFPreferencesCurrentUser, kCFPreferencesAnyHost, container)
        return sync(app, kCFPreferencesCurrentUser, kCFPreferencesAnyHost, container)
    }
}
