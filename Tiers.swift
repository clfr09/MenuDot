/// The three shelves. Each app with a menu bar icon sits on exactly one.
enum Tier: String, CaseIterable {
    case shown, hidden, always

    var title: String {
        switch self {
        case .shown:  return "Shown"
        case .hidden: return "Hidden behind the dot"
        case .always: return "Always hidden"
        }
    }
}

enum Policy {
    /// Whether an app on this shelf should be in the menu bar right now.
    static func allowed(_ tier: Tier, expanded: Bool) -> Bool {
        switch tier {
        case .shown:  return true
        case .hidden: return expanded
        case .always: return false
        }
    }

    /// First-run shelf: every app found in the menu bar starts on Shown, and the user
    /// drags it to where it belongs.
    static let initialTier: Tier = .shown

    /// Shelves for every tracked app: known ones keep theirs, new ones start on Shown.
    static func assign(tracked: [String], known: [String: Tier], exclude: Set<String>) -> [String: Tier] {
        var out: [String: Tier] = [:]
        for id in tracked where !exclude.contains(id) {
            out[id] = known[id] ?? .shown
        }
        return out
    }

    /// macOS 27.2 assessment mode: the bundle ids that keep their icons, or nil when nothing
    /// running has to be hidden (no assertion, so MenuDot's own dot stays too).
    static func allowlist(_ tiers: [String: Tier], running: Set<String>, me: String, expanded: Bool) -> [String]? {
        let hidden = Set(tiers.filter { !allowed($0.value, expanded: expanded) }.keys)
        guard !hidden.isDisjoint(with: running) else { return nil }
        return running.union(tiers.keys).union([me]).subtracting(hidden).sorted()
    }

    /// The switch state to write for each app.
    static func desired(_ tiers: [String: Tier], expanded: Bool) -> [String: Bool] {
        tiers.mapValues { allowed($0, expanded: expanded) }
    }
}
