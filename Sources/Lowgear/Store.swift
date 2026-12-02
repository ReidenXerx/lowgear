import AppKit
import Foundation
import LowgearCore
import ServiceManagement

/// One process shown in the menu.
struct Row: Identifiable, Hashable {
    var key: ProcessKey
    var id: ProcessKey { key }
    var name: String
    var command: String
    var cpu: Double
    var reason: String?
    var manual: Bool
}

@MainActor
final class Store: ObservableObject {
    @Published var config: Config { didSet { if config != oldValue { save(); tick() } } }
    /// On the efficiency cores now, because of Lowgear.
    @Published private(set) var lowered: [Row] = []
    /// The person's busiest processes that aren't lowered.
    @Published private(set) var busiest: [Row] = []
    @Published private(set) var processes: [ProcessSnapshot] = []
    @Published private(set) var invalid: [UUID: String] = [:]
    @Published private(set) var onBattery = false
    @Published private(set) var refused: Int = 0
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled

    private var applied: Set<ProcessKey> = []
    private var reasons: [ProcessKey: Reason] = [:]
    private var manual: [ProcessKey: Bool] = [:]
    private var lastCPU: [ProcessKey: UInt64] = [:]
    private var lastScan: UInt64 = 0
    private var scanning = false
    private var timer: Timer?
    private let me = getpid()
    let cores = System.coreCounts

    static let file: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Lowgear", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("config.json")
    }()

    /// Read-only: plans and shows, but never changes a process or the config file (snapshots).
    let readOnly: Bool

    init(readOnly: Bool = false) {
        self.readOnly = readOnly
        if let data = try? Data(contentsOf: Store.file), let c = try? JSONDecoder().decode(Config.self, from: data) { config = c }
        else { config = .defaults }
        save()
        tick()
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in Task { @MainActor in self?.tick() } }
    }

    func save() {
        guard !readOnly else { return }
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? enc.encode(config).write(to: Store.file, options: .atomic)
    }

    /// Scan off the main thread, then plan and apply here.
    func tick() {
        guard !scanning else { return }
        scanning = true
        let config = self.config
        Task.detached(priority: .utility) {
            let procs = System.processes()
            var cpu: [ProcessKey: UInt64] = [:]
            for p in procs { if let t = System.cpuTime(p.pid) { cpu[p.key] = t } }
            let battery = System.onBattery()
            let now = DispatchTime.now().uptimeNanoseconds, times = cpu
            await MainActor.run { self.apply(procs: procs, cpu: times, battery: battery, now: now, config: config) }
        }
    }

    private func apply(procs: [ProcessSnapshot], cpu: [ProcessKey: UInt64], battery: Bool, now: UInt64, config: Config) {
        scanning = false
        onBattery = battery
        let matcher = Matcher(config: config, onBattery: battery)
        invalid = matcher.invalid
        reasons = Planner.plan(processes: procs, matcher: matcher, never: [me])
        let alive = Set(procs.map(\.key))
        manual = manual.filter { alive.contains($0.key) }
        let (demote, restore) = Planner.diff(want: Set(reasons.keys), applied: applied, manual: manual, alive: alive)
        var refusedNow = 0
        for k in demote { if readOnly || System.setBackground(k.pid, true) { applied.insert(k) } else { refusedNow += 1 } }
        for k in restore { if !readOnly { System.setBackground(k.pid, false) }; applied.remove(k) }
        applied.formIntersection(alive)
        refused = refusedNow

        // CPU % since the last scan (100% = one core).
        let wall = lastScan > 0 ? Double(now - lastScan) : 0
        func percent(_ k: ProcessKey) -> Double {
            guard wall > 0, let t = cpu[k], let before = lastCPU[k], t >= before else { return 0 }
            return Double(t - before) / wall * 100
        }
        func row(_ p: ProcessSnapshot) -> Row {
            let r = reasons[p.key]
            return Row(key: p.key, name: p.name, command: shorten(p.command), cpu: percent(p.key),
                       reason: manual[p.key] == true ? "by hand" : r.map { $0.inherited ? "\($0.rule) (child)" : $0.rule }, manual: manual[p.key] != nil)
        }
        lowered = procs.filter { applied.contains($0.key) }.map(row).sorted { $0.cpu > $1.cpu }
        busiest = procs.filter { !applied.contains($0.key) && $0.pid != me }.map(row).filter { $0.cpu >= 1 }.sorted { $0.cpu > $1.cpu }.prefix(6).map { $0 }
        processes = procs
        lastCPU = cpu; lastScan = now
    }

    private func shorten(_ command: String) -> String {
        let home = NSHomeDirectory()
        let s = command.replacingOccurrences(of: home, with: "~")
        return s.count > 140 ? String(s.prefix(140)) + "…" : s
    }

    // MARK: actions

    func lower(_ row: Row) { manual[row.key] = true; tick() }
    func restore(_ row: Row) { manual[row.key] = false; tick() }

    /// Adds a rule matching this process's name to the "My rules" profile.
    func always(_ row: Row) {
        let pattern = "^" + NSRegularExpression.escapedPattern(for: row.name) + "$"
        let rule = Rule(name: row.name, pattern: pattern, field: .name)
        if let i = config.profiles.firstIndex(where: { $0.name == "My rules" }) { config.profiles[i].rules.append(rule) }
        else { config.profiles.append(Profile(name: "My rules", rules: [rule])) }
        manual[row.key] = nil
    }

    func setLaunchAtLogin(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
        catch { NSLog("Lowgear: launch at login: \(error)") }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// Puts everything Lowgear lowered back on all cores (on quit).
    func restoreAll() {
        guard !readOnly else { return }
        for k in applied { System.setBackground(k.pid, false) }
        applied.removeAll()
    }
}
