import Darwin
import Foundation

/// A point-in-time view of one user process that matched an agent definition.
struct ScannedProcess: Sendable, Equatable {
    var pid: Int32
    var providerKey: String
    var executableName: String
    /// CPU time in nanoseconds, derived from the machine timebase.
    var cpuTimeNanoseconds: UInt64
    var startedAt: Date?
}

/// Enumerates the current user's processes with public `libproc`/`sysctl` APIs
/// and classifies them against provider definitions.
///
/// Only executable names, argv markers and CPU counters are inspected — never
/// environment variables, working directories, file contents or conversations.
///
/// Classification is cached per process (PID + start time). Stable processes are
/// therefore classified once instead of on every scan, which keeps the periodic
/// scan cheap; long-lived shells and node processes are the expensive case.
final class ProcessScanner: @unchecked Sendable {
    /// Max argv bytes we are willing to copy from another process.
    private static let argvLimit = 64 * 1024

    /// Executables that launch agents as child scripts. Only these need argv.
    private static let runtimeNames: Set<String> = [
        "node", "bun", "deno", "uv", "python", "python3", "npx", "env",
        "bash", "sh", "zsh"
    ]

    private struct CachedClassification {
        let startKey: UInt64
        let path: String
        let name: String
        let providerKey: String?
    }

    private let queue = DispatchQueue(label: "com.stillon.process-scanner", qos: .utility)
    private var cache: [Int32: CachedClassification] = [:]
    private var descriptorSignature = ""

    func scan(descriptors: [AgentProviderDescriptor]) -> [ScannedProcess] {
        queue.sync {
            let signature = descriptors.map(\.key).sorted().joined(separator: "|")
            if signature != descriptorSignature {
                cache.removeAll(keepingCapacity: true)
                descriptorSignature = signature
            }
            return scanOnQueue(descriptors: descriptors)
        }
    }

    private func scanOnQueue(descriptors: [AgentProviderDescriptor]) -> [ScannedProcess] {
        guard !descriptors.isEmpty else { return [] }

        var timebase = mach_timebase_info_data_t()
        guard mach_timebase_info(&timebase) == KERN_SUCCESS, timebase.denom != 0 else { return [] }
        let nanosPerTick = Double(timebase.numer) / Double(timebase.denom)

        let uid = getuid()
        var results: [ScannedProcess] = []
        var nextCache: [Int32: CachedClassification] = [:]
        nextCache.reserveCapacity(cache.count + 32)

        for pid in allPIDs() where pid > 0 {
            var info = proc_bsdinfo()
            let infoSize = Int32(MemoryLayout<proc_bsdinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, infoSize) == infoSize else { continue }
            guard info.pbi_uid == uid else { continue }

            let startKey = UInt64(info.pbi_start_tvsec) &* 1_000_000 &+ UInt64(info.pbi_start_tvusec)
            let classification: CachedClassification

            if let cached = cache[pid], cached.startKey == startKey {
                classification = cached
            } else {
                let path = executablePath(pid: pid)
                let originalName = (path as NSString).lastPathComponent
                let name = originalName.lowercased()
                guard !name.isEmpty else { continue }

                // Match by executable name first; inspect argv only for runtimes.
                let directMatch = descriptors.contains { $0.executableNames.contains(name) }
                let argv: [String]
                if directMatch {
                    argv = []
                } else if Self.runtimeNames.contains(name) {
                    argv = arguments(pid: pid)
                } else {
                    argv = []
                }
                let provider = Self.classify(executableName: originalName, path: path, arguments: argv,
                                        descriptors: descriptors)
                classification = CachedClassification(startKey: startKey,
                                                      path: path,
                                                      name: name,
                                                      providerKey: provider?.key)
            }
            nextCache[pid] = classification

            guard let providerKey = classification.providerKey else { continue }

            let started = Date(timeIntervalSince1970: TimeInterval(info.pbi_start_tvsec)
                               + TimeInterval(info.pbi_start_tvusec) / 1_000_000)

            results.append(ScannedProcess(pid: pid,
                                          providerKey: providerKey,
                                          executableName: classification.name,
                                          cpuTimeNanoseconds: Self.nanoseconds(fromTicks: cpuTicks(pid: pid),
                                                                          nanosPerTick: nanosPerTick),
                                          startedAt: started))
        }

        cache = nextCache
        return results
    }

    /// Converts mach ticks to nanoseconds without ever trapping.
    static func nanoseconds(fromTicks ticks: UInt64, nanosPerTick: Double) -> UInt64 {
        let value = Double(ticks) * nanosPerTick
        guard value.isFinite, value >= 0, value < Double(UInt64.max) else { return 0 }
        return UInt64(value)
    }

    /// Pure classification logic, unit-tested without touching real processes.
    static func classify(executableName: String,
                         path: String,
                         arguments: [String],
                         descriptors: [AgentProviderDescriptor]) -> AgentProviderID? {
        let lowerName = executableName.lowercased()
        let lowerPath = path.lowercased()
        let joined = arguments.joined(separator: " ").lowercased()

        // Skip StillOn itself and its helper.
        if lowerName == "stillon" || lowerName == "com.stillon.helper" { return nil }

        // Desktop apps share names with the CLIs (Claude.app runs `Claude`,
        // ChatGPT.app ships `Codex …` helpers). Inside an app bundle or
        // framework only an exact, case-sensitive name counts: the CLIs are
        // lowercase, the desktop apps are capitalized.
        let insideBundle = lowerPath.contains(".app/") || lowerPath.contains(".framework/")

        // 1. Executable name match.
        for descriptor in descriptors {
            if descriptor.executableNames.contains(executableName) { return descriptor.id }
            if !insideBundle, descriptor.executableNames.contains(where: { $0.lowercased() == lowerName }) {
                return descriptor.id
            }
        }

        // 2. Argv marker match (agents started through node, bun, deno, uv…).
        //    Only the command line is checked, never the executable's own
        //    path: folder names such as `Application Support/Codex` would
        //    otherwise turn unrelated processes into agents.
        for descriptor in descriptors {
            for marker in descriptor.argvMarkers where !marker.isEmpty {
                if joined.contains(marker.lowercased()) {
                    return descriptor.id
                }
            }
        }
        return nil
    }

    // MARK: - libproc helpers

    private func allPIDs() -> [pid_t] {
        let byteCount = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)
        guard byteCount > 0 else { return [] }
        let capacity = Int(byteCount) / MemoryLayout<pid_t>.size + 64
        var pids = [pid_t](repeating: 0, count: capacity)
        let written = proc_listpids(UInt32(PROC_ALL_PIDS), 0, &pids,
                                    Int32(capacity * MemoryLayout<pid_t>.size))
        guard written > 0 else { return [] }
        return Array(pids.prefix(Int(written) / MemoryLayout<pid_t>.size))
    }

    private func executablePath(pid: pid_t) -> String {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return "" }
        return String(cString: buffer)
    }

    /// Reads `KERN_PROCARGS2`, which is permitted for the current user's own
    /// processes. Returns an empty array when the kernel refuses.
    private func arguments(pid: pid_t) -> [String] {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 0, size <= Self.argvLimit else { return [] }

        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0,
              size >= MemoryLayout<Int32>.size else { return [] }

        let argc = buffer.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }
        guard argc > 0, argc < 512 else { return [] }

        var index = MemoryLayout<Int32>.size
        while index < size, buffer[index] != 0 { index += 1 }   // executable path
        while index < size, buffer[index] == 0 { index += 1 }   // NUL padding

        var args: [String] = []
        var current: [UInt8] = []
        while index < size, args.count < Int(argc) {
            let byte = buffer[index]
            if byte == 0 {
                if !current.isEmpty {
                    args.append(String(decoding: current, as: UTF8.self))
                    current.removeAll(keepingCapacity: true)
                }
            } else {
                current.append(byte)
            }
            index += 1
        }
        return args
    }

    /// Total CPU time in mach absolute ticks, or 0 when the kernel cannot
    /// report it. `PROC_PIDTASKINFO` is the stable, fixed-size libproc call.
    private func cpuTicks(pid: pid_t) -> UInt64 {
        var info = proc_taskinfo()
        let size = Int32(MemoryLayout<proc_taskinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, size) == size else { return 0 }
        let (total, overflow) = info.pti_total_user.addingReportingOverflow(info.pti_total_system)
        return overflow ? 0 : total
    }
}

/// Finds agent executables in the usual install locations plus the user's PATH.
enum AgentInstallDetector {
    static func locate(_ executableName: String) -> URL? {
        var directories: [String] = []
        if let path = ProcessInfo.processInfo.environment["PATH"] {
            directories.append(contentsOf: path.split(separator: ":").map(String.init))
        }
        directories.append(contentsOf: [
            "\(NSHomeDirectory())/.claude/local",
            "\(NSHomeDirectory())/.local/bin",
            "\(NSHomeDirectory())/.npm-global/bin",
            "\(NSHomeDirectory())/.bun/bin",
            "\(NSHomeDirectory())/.volta/bin",
            "\(NSHomeDirectory())/.opencode/bin",
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/usr/bin"
        ])

        for directory in directories {
            let candidate = URL(fileURLWithPath: directory).appendingPathComponent(executableName)
            if FileManager.default.isExecutableFile(atPath: candidate.path) {
                return candidate
            }
        }
        return nil
    }
}
