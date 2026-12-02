import Foundation

/// A process as the planner sees it. `key` tells apart a reused pid from the process that had it before.
public struct ProcessSnapshot: Hashable, Sendable {
    public var pid: Int32
    public var ppid: Int32
    public var name: String
    public var path: String
    public var command: String
    public var started: UInt64

    public init(pid: Int32, ppid: Int32, name: String, path: String, command: String, started: UInt64) {
        self.pid = pid; self.ppid = ppid; self.name = name; self.path = path; self.command = command; self.started = started
    }

    public var key: ProcessKey { ProcessKey(pid: pid, started: started) }
}

public struct ProcessKey: Hashable, Sendable, Codable {
    public var pid: Int32
    public var started: UInt64
    public init(pid: Int32, started: UInt64) { self.pid = pid; self.started = started }
}

/// Why a process should be on the efficiency cores.
public struct Reason: Hashable, Sendable {
    public var rule: String
    public var profile: String
    /// Matched through its parent rather than directly.
    public var inherited: Bool
}

/// Compiled rules, ready to match many processes.
public struct Matcher: Sendable {
    struct Compiled: @unchecked Sendable { let rule: Rule; let profile: String; let regex: NSRegularExpression }
    let compiled: [Compiled]
    /// Rules whose pattern doesn't compile, with the error.
    public let invalid: [UUID: String]

    public init(config: Config, onBattery: Bool) {
        var compiled: [Compiled] = [], invalid: [UUID: String] = [:]
        guard !config.paused else { self.compiled = []; self.invalid = [:]; return }
        for profile in config.profiles where profile.enabled && (!profile.onlyOnBattery || onBattery) {
            for rule in profile.rules where rule.enabled && !rule.pattern.isEmpty {
                do { compiled.append(Compiled(rule: rule, profile: profile.name, regex: try NSRegularExpression(pattern: rule.pattern, options: [.caseInsensitive]))) }
                catch { invalid[rule.id] = error.localizedDescription }
            }
        }
        self.compiled = compiled; self.invalid = invalid
    }

    /// The first rule that matches this process, if any.
    public func match(_ p: ProcessSnapshot, skipCommand: Bool = false) -> (Rule, String)? {
        for c in compiled where !(skipCommand && c.rule.field == .command) {
            let text = c.rule.field == .name ? p.name : c.rule.field == .path ? p.path : p.command
            if c.regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil { return (c.rule, c.profile) }
        }
        return nil
    }

    /// Every process a single rule matches (for the rule editor's live preview).
    public static func preview(_ rule: Rule, in processes: [ProcessSnapshot]) -> [ProcessSnapshot]? {
        guard let regex = try? NSRegularExpression(pattern: rule.pattern, options: [.caseInsensitive]) else { return nil }
        return processes.filter { p in
            if rule.field == .command && Planner.shells.contains(p.name) { return false }
            let text = rule.field == .name ? p.name : rule.field == .path ? p.path : p.command
            return regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
        }
    }
}

public enum Planner {
    /// Shells running a script (`zsh -c "…"`) carry the whole script as their command line, so a shell
    /// that merely mentions a pattern (a grep, a test) would match. Shells never match on their command
    /// line; whatever they start still matches on its own.
    public static let shells: Set<String> = ["sh", "bash", "zsh", "fish", "dash", "ksh", "tcsh", "csh", "-zsh", "-bash", "-sh"]

    /// Which processes belong on the efficiency cores: direct matches, then (for rules that ask)
    /// everything they started. `never` is excluded with its descendants (this app, the person's shells).
    public static func plan(processes: [ProcessSnapshot], matcher: Matcher, never: Set<Int32> = []) -> [ProcessKey: Reason] {
        var out: [ProcessKey: Reason] = [:]
        var children: [Int32: [ProcessSnapshot]] = [:]
        for p in processes { children[p.ppid, default: []].append(p) }
        var spread: [(ProcessSnapshot, Reason)] = []
        for p in processes where !never.contains(p.pid) {
            guard let (rule, profile) = matcher.match(p, skipCommand: shells.contains(p.name)) else { continue }
            let reason = Reason(rule: rule.name, profile: profile, inherited: false)
            out[p.key] = reason
            if rule.includeChildren { spread.append((p, reason)) }
        }
        var seen = Set(out.keys.map(\.pid))
        while let (parent, reason) = spread.popLast() {
            for child in children[parent.pid] ?? [] where !never.contains(child.pid) && !seen.contains(child.pid) {
                seen.insert(child.pid)
                out[child.key] = Reason(rule: reason.rule, profile: reason.profile, inherited: true)
                spread.append((child, reason))
            }
        }
        return out
    }

    /// What to change, given what should be demoted, what this app demoted earlier, and the person's
    /// one-off choices (true: keep on E-cores, false: keep on all cores).
    public static func diff(want: Set<ProcessKey>, applied: Set<ProcessKey>, manual: [ProcessKey: Bool], alive: Set<ProcessKey>) -> (demote: Set<ProcessKey>, restore: Set<ProcessKey>) {
        var target = want
        for (k, onE) in manual { if onE { target.insert(k) } else { target.remove(k) } }
        target.formIntersection(alive)
        return (target.subtracting(applied), applied.intersection(alive).subtracting(target))
    }
}
