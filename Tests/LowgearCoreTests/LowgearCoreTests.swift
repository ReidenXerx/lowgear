import XCTest
@testable import LowgearCore

final class MatcherTests: XCTestCase {
    func p(_ pid: Int32, _ command: String, ppid: Int32 = 1, name: String = "node") -> ProcessSnapshot {
        ProcessSnapshot(pid: pid, ppid: ppid, name: name, path: "/usr/local/bin/\(name)", command: command, started: UInt64(pid) * 10)
    }

    let matcher = Matcher(config: .defaults, onBattery: false)

    func matches(_ command: String) -> String? { matcher.match(p(1, command))?.0.name }

    func testDevServersMatch() {
        // The real command lines from a CRACO dev server and its wrappers.
        XCTAssertEqual(matches("node /Users/me/app/node_modules/@craco/craco/dist/scripts/start.js --config /Users/me/app/craco.config.js"), "Create React App / CRACO")
        XCTAssertEqual(matches("node /Users/me/app/node_modules/.bin/craco start --config x.js"), "Create React App / CRACO")
        XCTAssertEqual(matches("node /Users/me/app/node_modules/react-scripts/scripts/start.js"), "Create React App / CRACO")
        XCTAssertEqual(matches("node /x/node_modules/.bin/webpack serve --mode development"), "webpack dev server")
        XCTAssertEqual(matches("node /x/node_modules/.bin/vite"), "Vite")
        XCTAssertEqual(matches("node /x/node_modules/vite/bin/vite.js --port 5173"), "Vite")
        XCTAssertEqual(matches("node /x/node_modules/.bin/next dev"), "Next.js dev")
        XCTAssertEqual(matches("next-server (v15.1.0)"), "Next.js dev")
        XCTAssertEqual(matches("node /x/node_modules/.bin/storybook dev -p 6006"), "Storybook")
    }

    func testIndexersMatch() {
        XCTAssertEqual(matches("node /Users/me/.nvm/versions/node/v22/bin/gitnexus analyze ."), "GitNexus analyze")
        XCTAssertEqual(matches("node /x/node_modules/typescript/bin/tsc -p tsconfig.json --watch"), "TypeScript watch")
        XCTAssertEqual(matches("tsc -w"), "TypeScript watch")
    }

    func testLookalikesDontMatch() {
        XCTAssertNil(matches("node /x/node_modules/.bin/vite build"))          // a build you wait for
        XCTAssertNil(matches("node /Users/me/vite-project/server.js"))
        XCTAssertNil(matches("node /x/node_modules/.bin/next build"))
        XCTAssertNil(matches("node /Users/me/.nvm/bin/gitnexus mcp --http --port 39100"))  // the long-lived MCP server
        XCTAssertNil(matches("tsc -p . --watchFile priorityPollingInterval"))
        XCTAssertNil(matches("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"))
        XCTAssertNil(matches("claude --resume abc"))
    }

    func testPausedAndDisabledMatchNothing() {
        var c = Config.defaults; c.paused = true
        XCTAssertNil(Matcher(config: c, onBattery: false).match(p(1, "tsc -w")))
        c = .defaults; c.profiles[1].enabled = false
        XCTAssertNil(Matcher(config: c, onBattery: false).match(p(1, "tsc -w")))
        c = .defaults; c.profiles[1].rules[1].enabled = false
        XCTAssertNil(Matcher(config: c, onBattery: false).match(p(1, "tsc -w")))
    }

    func testBatteryOnlyProfiles() {
        var c = Config.defaults; c.profiles[1].onlyOnBattery = true
        XCTAssertNil(Matcher(config: c, onBattery: false).match(p(1, "tsc -w")))
        XCTAssertNotNil(Matcher(config: c, onBattery: true).match(p(1, "tsc -w")))
    }

    func testInvalidPatternIsReportedNotFatal() {
        let bad = Rule(name: "bad", pattern: "(unclosed")
        let c = Config(profiles: [Profile(name: "x", rules: [bad, Rule(name: "ok", pattern: "tsc")])])
        let m = Matcher(config: c, onBattery: false)
        XCTAssertNotNil(m.invalid[bad.id])
        XCTAssertEqual(m.match(p(1, "tsc -w"))?.0.name, "ok")
    }

    func testFields() {
        let r = Rule(name: "by name", pattern: "^yes$", field: .name)
        let c = Config(profiles: [Profile(name: "x", rules: [r])])
        XCTAssertNotNil(Matcher(config: c, onBattery: false).match(p(1, "anything", name: "yes")))
        XCTAssertNil(Matcher(config: c, onBattery: false).match(p(1, "yes", name: "node")))
    }
}

final class NameTests: XCTestCase {
    func testDisplayNames() {
        XCTAssertEqual(System.displayName(comm: "Brave Browser H", path: "/Applications/Brave Browser.app/Contents/Frameworks/x/Brave Browser Helper (Renderer)", argv0: nil), "Brave Browser Helper (Renderer)")
        XCTAssertEqual(System.displayName(comm: "2.1.325", path: "/Users/me/.local/share/claude/versions/2.1.325", argv0: "claude"), "claude")
        XCTAssertEqual(System.displayName(comm: "node", path: "", argv0: nil), "node")
    }
}

final class PlannerTests: XCTestCase {
    func p(_ pid: Int32, _ ppid: Int32, _ command: String) -> ProcessSnapshot {
        ProcessSnapshot(pid: pid, ppid: ppid, name: "node", path: "/bin/node", command: command, started: UInt64(pid))
    }

    func testChildrenFollowTheirMatchedParent() {
        let procs = [p(10, 1, "zsh"), p(11, 10, "node .bin/craco start"), p(12, 11, "node start.js worker"), p(13, 12, "esbuild --service"), p(20, 1, "node other.js")]
        let plan = Planner.plan(processes: procs, matcher: Matcher(config: .defaults, onBattery: false))
        XCTAssertEqual(Set(plan.keys.map(\.pid)), [11, 12, 13])
        XCTAssertFalse(plan[procs[1].key]!.inherited)
        XCTAssertTrue(plan[procs[3].key]!.inherited)
    }

    func testShellsThatMentionAPatternDontMatchButWhatTheyStartDoes() {
        func sh(_ pid: Int32, _ ppid: Int32, _ command: String) -> ProcessSnapshot {
            ProcessSnapshot(pid: pid, ppid: ppid, name: "zsh", path: "/bin/zsh", command: command, started: UInt64(pid))
        }
        let procs = [sh(10, 1, "/bin/zsh -c grep 'craco start' notes.md"), p(11, 10, "grep craco start notes.md"),
                     sh(20, 1, "/bin/zsh -c cd app && npx craco start"), p(21, 20, "node .bin/craco start"), p(22, 21, "worker")]
        let plan = Planner.plan(processes: procs, matcher: Matcher(config: .defaults, onBattery: false))
        XCTAssertEqual(Set(plan.keys.map(\.pid)), [11, 21, 22])   // the grep itself is harmless and short-lived
    }

    func testChildrenStayWhenTheRuleSaysSo() {
        var c = Config.defaults; c.profiles[0].rules[0].includeChildren = false
        let procs = [p(11, 1, "node .bin/craco start"), p(12, 11, "esbuild --service")]
        XCTAssertEqual(Set(Planner.plan(processes: procs, matcher: Matcher(config: c, onBattery: false)).keys.map(\.pid)), [11])
    }

    func testNeverListIsRespectedWithItsDescendants() {
        let procs = [p(11, 1, "node .bin/craco start"), p(12, 11, "worker")]
        XCTAssertTrue(Planner.plan(processes: procs, matcher: Matcher(config: .defaults, onBattery: false), never: [11]).isEmpty)
    }

    func testDiffAppliesManualChoicesAndOnlyRestoresWhatItChanged() {
        let a = ProcessKey(pid: 1, started: 1), b = ProcessKey(pid: 2, started: 2), c = ProcessKey(pid: 3, started: 3), gone = ProcessKey(pid: 4, started: 4)
        // a: wanted, not yet applied. b: applied, no longer wanted. c: wanted, but the person restored it by hand.
        let d = Planner.diff(want: [a, c], applied: [b, gone], manual: [c: false], alive: [a, b, c])
        XCTAssertEqual(d.demote, [a])
        XCTAssertEqual(d.restore, [b])
        // A manual "send to E-cores" works without any rule.
        XCTAssertEqual(Planner.diff(want: [], applied: [], manual: [b: true], alive: [b]).demote, [b])
    }

    func testReusedPidIsANewProcess() {
        let old = ProcessKey(pid: 5, started: 100), new = ProcessKey(pid: 5, started: 200)
        let d = Planner.diff(want: [], applied: [old], manual: [:], alive: [new])
        XCTAssertTrue(d.restore.isEmpty)   // never touch the new process that reused the pid
    }
}
