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

    /// First-run shelf for an app, from where Bartender had saved its icon
    /// (points from the right edge: <1000 shown, <10000 behind the dot, beyond that always hidden).
    /// An app already switched off by hand starts on Always hidden.
    static func initialTier(position: Double?, currentlyAllowed: Bool) -> Tier {
        if !currentlyAllowed { return .always }
        guard let p = position else { return .hidden }
        if p < 1000 { return .shown }
        if p < 10000 { return .hidden }
        return .always
    }

    /// Shelves for every tracked app: known ones keep theirs, new ones go behind the dot.
    static func assign(tracked: [String], known: [String: Tier], exclude: Set<String>) -> [String: Tier] {
        var out: [String: Tier] = [:]
        for id in tracked where !exclude.contains(id) {
            out[id] = known[id] ?? .hidden
        }
        return out
    }

    /// The switch state to write for each app.
    static func desired(_ tiers: [String: Tier], expanded: Bool) -> [String: Bool] {
        tiers.mapValues { allowed($0, expanded: expanded) }
    }
}
