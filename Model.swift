import AppKit
import SwiftUI

// MARK: - Model

@MainActor
final class Model: ObservableObject {
    static let me = Bundle.main.bundleIdentifier ?? "com.glebo.MenuDot"
    @Published var tiers: [String: Tier] = [:]
    @Published var expanded = false
    private let defaults: UserDefaults
    /// Read-only models (the screenshot tool) never touch the menu bar switches.
    private let readOnly: Bool
    /// Apps MenuDot switched off. Switched back on at quit so nothing stays hidden for good.
    private var switchedOff: Set<String> {
        get { Set(defaults.stringArray(forKey: "switchedOff") ?? []) }
        set { defaults.set(newValue.sorted(), forKey: "switchedOff") }
    }

    init(defaults: UserDefaults = .standard, readOnly: Bool = false) {
        self.defaults = defaults
        self.readOnly = readOnly
        let saved = defaults.dictionary(forKey: "tiers") as? [String: String] ?? [:]
        tiers = saved.compactMapValues(Tier.init(rawValue:))
        if saved.isEmpty, !readOnly { firstRun() }
        if !readOnly { refresh() }
    }

    /// First launch: take the layout Bartender left behind.
    private func firstRun() {
        guard let arr = TrackedStore.read() else { return }
        for (id, allowed) in Tracked.states(in: arr) where id != Model.me {
            tiers[id] = Policy.initialTier(position: Self.savedPosition(id), currentlyAllowed: allowed)
        }
        save()
    }

    private static func savedPosition(_ id: String) -> Double? {
        guard let keys = CFPreferencesCopyKeyList(id as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String] else { return nil }
        let positions = keys.filter { $0.hasPrefix("NSStatusItem Preferred Position") }.compactMap {
            (CFPreferencesCopyValue($0 as CFString, id as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? NSNumber)?.doubleValue
        }
        return positions.min()
    }

    private func save() {
        defaults.set(tiers.mapValues(\.rawValue), forKey: "tiers")
    }

    /// Pick up apps that appeared since last time (they go behind the dot) and write the switches.
    func refresh() {
        guard let arr = TrackedStore.read() else { return }
        let tracked = Tracked.states(in: arr).map(\.id)
        let assigned = Policy.assign(tracked: tracked, known: tiers, exclude: [Model.me])
        // keep shelves of apps that are not tracked right now (not running) so they come back where they were
        tiers = tiers.merging(assigned) { _, new in new }
        save()
        write(arr)
    }

    private func write(_ arr: [Any]) {
        let tracked = Set(Tracked.states(in: arr).map(\.id))
        let want = Policy.desired(tiers.filter { tracked.contains($0.key) }, expanded: expanded)
        let result = Tracked.setting(want, in: arr)
        guard !result.changed.isEmpty, !readOnly else { return }
        if TrackedStore.write(result.array) {
            switchedOff = switchedOff.union(want.filter { !$0.value }.keys).subtracting(want.filter { $0.value }.keys)
        }
    }

    func move(_ id: String, to tier: Tier) {
        tiers[id] = tier
        save()
        if let arr = TrackedStore.read() { write(arr) }
    }

    func setExpanded(_ on: Bool) {
        expanded = on
        if let arr = TrackedStore.read() { write(arr) }
    }

    /// Quit: switch back on everything MenuDot switched off.
    func releaseAll() {
        guard let arr = TrackedStore.read() else { return }
        let want = Dictionary(uniqueKeysWithValues: switchedOff.map { ($0, true) })
        let r = Tracked.setting(want, in: arr)
        if r.changed.isEmpty || TrackedStore.write(r.array) { switchedOff = [] }
    }

    func apps(on tier: Tier) -> [String] {
        // apps no longer installed (Bartender) stay remembered but are not shown
        tiers.filter { $0.value == tier && Self.url($0.key) != nil }.map(\.key).sorted { Self.name($0).localizedCaseInsensitiveCompare(Self.name($1)) == .orderedAscending }
    }

    static func url(_ id: String) -> URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) }
    static func name(_ id: String) -> String {
        guard let u = url(id) else { return id }
        return FileManager.default.displayName(atPath: u.path).replacingOccurrences(of: ".app", with: "")
    }
    /// 20 pt copies of app icons, built while the shelf is open and dropped when it closes.
    static var iconCache: [String: NSImage] = [:]
    static func icon(_ id: String) -> NSImage {
        if let i = iconCache[id] { return i }
        let size = NSSize(width: 20, height: 20)
        let small = NSImage(size: size)
        if let u = url(id) {
            let big = NSWorkspace.shared.icon(forFile: u.path)
            small.lockFocus()
            big.draw(in: NSRect(origin: .zero, size: size))
            small.unlockFocus()
        }
        iconCache[id] = small
        return small
    }
}
