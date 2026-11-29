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
    /// macOS 27.2 hides through assessment mode; nil on macOS 26, which uses the switches.
    private var concealer: Concealer?
    private var accessURL: URL?
    private(set) var needsAccess = false
    /// Apps MenuDot switched off. Switched back on at quit so nothing stays hidden for good.
    private var switchedOff: Set<String> {
        get { Set(defaults.stringArray(forKey: "switchedOff") ?? []) }
        set { defaults.set(newValue.sorted(), forKey: "switchedOff") }
    }

    init(defaults: UserDefaults = .standard, readOnly: Bool = false) {
        self.defaults = defaults
        self.readOnly = readOnly
        if !readOnly {
            if let bookmark = defaults.data(forKey: "preferencesAccess") {
                var stale = false
                if let url = try? URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope, .withoutUI], relativeTo: nil, bookmarkDataIsStale: &stale),
                   url.startAccessingSecurityScopedResource() {
                    accessURL = url
                    if stale { rememberAccess(url) }
                }
            }
            needsAccess = TrackedStore.read() == nil
            if needsAccess { concealer = Concealer.make() }
        }
        let saved = defaults.dictionary(forKey: "tiers") as? [String: String] ?? [:]
        tiers = saved.compactMapValues(Tier.init(rawValue:))
        if saved.isEmpty, !readOnly { firstRun() }
        if !readOnly { refresh() }
    }

    static var preferencesDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Group Containers/group.com.apple.controlcenter/Library/Preferences", isDirectory: true)
    }

    private func rememberAccess(_ url: URL) {
        if let data = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) {
            defaults.set(data, forKey: "preferencesAccess")
        }
    }

    func usePreferencesDirectory(_ url: URL) -> Bool {
        guard url.standardizedFileURL.path == Self.preferencesDirectory.standardizedFileURL.path else { return false }
        let scoped = url.startAccessingSecurityScopedResource()
        guard TrackedStore.read() != nil else {
            if scoped { url.stopAccessingSecurityScopedResource() }
            return false
        }
        if scoped { accessURL = url }
        rememberAccess(url)
        needsAccess = false
        concealer?.releaseAll()
        concealer = nil
        refresh()
        return true
    }

    /// First launch: every app currently in the menu bar starts on Shown.
    private func firstRun() {
        guard let arr = TrackedStore.read() else { return }
        for (id, _) in Tracked.states(in: arr) where id != Model.me {
            tiers[id] = Policy.initialTier
        }
        save()
    }

    private func save() {
        defaults.set(tiers.mapValues(\.rawValue), forKey: "tiers")
    }

    /// Pick up apps that appeared since last time (they start on Shown) and write the switches.
    func refresh() {
        guard let arr = TrackedStore.read() else {
            apply()
            return
        }
        let tracked = Tracked.states(in: arr).map(\.id)
        let assigned = Policy.assign(tracked: tracked, known: tiers, exclude: [Model.me])
        // keep shelves of apps that are not tracked right now (not running) so they come back where they were
        tiers = tiers.merging(assigned) { _, new in new }
        save()
        apply(arr)
    }

    /// Puts the menu bar in step with the shelves and the dot.
    private func apply(_ arr: [Any]? = nil) {
        guard !readOnly else { return }
        if let concealer {
            let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
            concealer.apply(allowing: Policy.allowlist(tiers, running: running, me: Model.me, expanded: expanded))
        } else if let arr = arr ?? TrackedStore.read() {
            write(arr)
        }
    }

    private func write(_ arr: [Any]) {
        let tracked = Set(Tracked.states(in: arr).map(\.id))
        let want = Policy.desired(tiers.filter { tracked.contains($0.key) }, expanded: expanded)
        let result = Tracked.setting(want, in: arr)
        guard !result.changed.isEmpty, !readOnly else { return }
        if TrackedStore.write(result.array) {
            switchedOff = switchedOff.union(result.changed.filter { want[$0] == false }).subtracting(want.filter { $0.value }.keys)
        }
    }

    func move(_ id: String, to tier: Tier) {
        tiers[id] = tier
        save()
        apply()
    }

    func setExpanded(_ on: Bool) {
        expanded = on
        apply()
    }

    /// Quit: show everything MenuDot hid.
    func releaseAll() {
        concealer?.releaseAll()
        releaseSwitches()
    }

    /// Switch back on everything MenuDot switched off.
    private func releaseSwitches() {
        guard !switchedOff.isEmpty, let arr = TrackedStore.read() else { return }
        let want = Dictionary(uniqueKeysWithValues: switchedOff.map { ($0, true) })
        let r = Tracked.setting(want, in: arr)
        if r.changed.isEmpty || TrackedStore.write(r.array) { switchedOff = [] }
    }

    func apps(on tier: Tier) -> [String] {
        // apps no longer installed stay remembered but are not shown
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
