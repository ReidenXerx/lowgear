import Foundation

/// What a rule's pattern is matched against.
public enum MatchField: String, Codable, CaseIterable, Sendable {
    /// The whole command line: executable path and arguments.
    case command
    /// The process name (what Activity Monitor shows, up to 16 characters).
    case name
    /// The executable's full path.
    case path
}

/// One pattern that sends matching processes to the efficiency cores.
public struct Rule: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    /// A regular expression (case-insensitive), searched anywhere in `field`.
    public var pattern: String
    public var field: MatchField
    /// Also demote everything the matched process starts (workers, compilers, helpers).
    public var includeChildren: Bool
    public var enabled: Bool

    public init(id: UUID = UUID(), name: String, pattern: String, field: MatchField = .command, includeChildren: Bool = true, enabled: Bool = true) {
        self.id = id; self.name = name; self.pattern = pattern; self.field = field
        self.includeChildren = includeChildren; self.enabled = enabled
    }
}

/// A named group of rules that's switched on and off together.
public struct Profile: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var enabled: Bool
    /// Only applies while the Mac runs on battery.
    public var onlyOnBattery: Bool
    public var rules: [Rule]

    public init(id: UUID = UUID(), name: String, enabled: Bool = true, onlyOnBattery: Bool = false, rules: [Rule]) {
        self.id = id; self.name = name; self.enabled = enabled; self.onlyOnBattery = onlyOnBattery; self.rules = rules
    }
}

public struct Config: Codable, Hashable, Sendable {
    public var version: Int = 1
    public var paused: Bool = false
    public var profiles: [Profile]

    public init(paused: Bool = false, profiles: [Profile]) { self.paused = paused; self.profiles = profiles }

    /// The starter profiles: long-running dev servers and code indexers.
    public static let defaults = Config(profiles: [
        Profile(name: "Dev servers", rules: [
            Rule(name: "Create React App / CRACO", pattern: #"(react-scripts|craco)(\.js)?["']?\s+start\b|/(react-scripts|@craco/craco)/.*scripts/start\.js"#),
            Rule(name: "webpack dev server", pattern: #"webpack(-cli)?(\.js)?\s+(serve|dev)\b|webpack-dev-server"#),
            Rule(name: "Vite", pattern: #"/vite(/bin/vite\.js|\.js)?(\s+(dev|serve)\b|\s*$|\s+--)"#),
            Rule(name: "Next.js dev", pattern: #"\bnext(/dist/bin/next)?\s+dev\b|next-server|next/dist/server/lib/start-server"#),
            Rule(name: "Storybook", pattern: #"storybook(\.js)?\s+dev\b|start-storybook"#),
        ]),
        Profile(name: "Indexers", rules: [
            Rule(name: "GitNexus analyze", pattern: #"gitnexus(\.js)?\s+(analyze|index)\b"#),
            Rule(name: "TypeScript watch", pattern: #"\btsc(\.js)?\s+(.*\s)?(--watch|-w)\b"#),
        ]),
    ])
}
