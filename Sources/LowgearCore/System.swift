import Darwin
import Foundation
import IOKit.ps

/// Reading processes and changing their scheduling. Only the person's own processes: the system
/// doesn't let an unprivileged app demote anyone else's, and Lowgear never asks for privileges.
public enum System {
    static let timebase: (numer: UInt64, denom: UInt64) = {
        var tb = mach_timebase_info(); mach_timebase_info(&tb)
        return (UInt64(tb.numer), UInt64(max(tb.denom, 1)))
    }()

    /// All processes owned by this user, with their command lines.
    public static func processes() -> [ProcessSnapshot] {
        let uid = getuid()
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(count) + 64)
        let got = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        var out: [ProcessSnapshot] = []
        out.reserveCapacity(got)
        for pid in pids.prefix(max(0, got)) where pid > 0 {
            var info = proc_bsdinfo()
            guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, Int32(MemoryLayout<proc_bsdinfo>.size)) == Int32(MemoryLayout<proc_bsdinfo>.size),
                  info.pbi_uid == uid else { continue }
            let name = withUnsafeBytes(of: info.pbi_comm) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
            var pathBuf = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
            let path = proc_pidpath(pid, &pathBuf, UInt32(pathBuf.count)) > 0 ? String(cString: pathBuf) : ""
            let args = arguments(pid) ?? []
            let command = args.isEmpty ? path : args.joined(separator: " ")
            out.append(ProcessSnapshot(pid: pid, ppid: Int32(info.pbi_ppid), name: displayName(comm: name, path: path, argv0: args.first), path: path, command: command,
                                       started: info.pbi_start_tvsec &* 1_000_000 &+ info.pbi_start_tvusec))
        }
        return out
    }

    /// The kernel's name is cut at 16 characters ("Brave Browser H"), so prefer the executable's file
    /// name. Version-named binaries (Claude Code's "2.1.325") get the name they were started as.
    public static func displayName(comm: String, path: String, argv0: String?) -> String {
        var name = path.isEmpty ? comm : (path as NSString).lastPathComponent
        if name.allSatisfy({ $0.isNumber || $0 == "." }), let a = argv0, !a.isEmpty { name = (a as NSString).lastPathComponent }
        return name.isEmpty ? comm : name
    }

    /// argv of a process (KERN_PROCARGS2: argc, the exec path, padding, then argv).
    static func arguments(_ pid: pid_t) -> [String]? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buf = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buf, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return nil }
        let argc = buf.withUnsafeBytes { $0.load(as: Int32.self) }
        var i = MemoryLayout<Int32>.size
        while i < size && buf[i] != 0 { i += 1 }        // exec path
        while i < size && buf[i] == 0 { i += 1 }        // padding
        var args: [String] = []
        while args.count < argc && i < size {
            let start = i
            while i < size && buf[i] != 0 { i += 1 }
            args.append(String(decoding: buf[start..<i], as: UTF8.self))
            i += 1
        }
        return args
    }

    /// CPU time used so far, in nanoseconds.
    public static func cpuTime(_ pid: Int32) -> UInt64? {
        var ru = rusage_info_v2()
        let r = withUnsafeMutablePointer(to: &ru) { $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V2, $0) } }
        guard r == 0 else { return nil }
        // On Apple Silicon these are mach ticks, not nanoseconds.
        return (ru.ri_user_time &+ ru.ri_system_time) &* timebase.numer / timebase.denom
    }

    /// Whether the process is in the background band (efficiency cores only, throttled disk I/O).
    public static func isBackground(_ pid: Int32) -> Bool {
        errno = 0
        let v = getpriority(PRIO_DARWIN_PROCESS, id_t(pid))
        return errno == 0 && v == 1
    }

    /// Moves a process into or out of the background band. Returns false if the system refused.
    @discardableResult
    public static func setBackground(_ pid: Int32, _ on: Bool) -> Bool {
        setpriority(PRIO_DARWIN_PROCESS, id_t(pid), on ? PRIO_DARWIN_BG : 0) == 0
    }

    /// True when the Mac runs on battery.
    public static func onBattery() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? else { return false }
        return type == kIOPSBatteryPowerValue
    }

    public static var coreCounts: (performance: Int, efficiency: Int) {
        func read(_ name: String) -> Int { var v: Int32 = 0; var s = MemoryLayout<Int32>.size; return sysctlbyname(name, &v, &s, nil, 0) == 0 ? Int(v) : 0 }
        return (read("hw.perflevel0.logicalcpu"), read("hw.perflevel1.logicalcpu"))
    }
}
