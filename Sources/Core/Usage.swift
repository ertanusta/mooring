import Darwin
import Foundation

struct Usage: Equatable {
    var memory: UInt64 // bytes, as Activity Monitor counts them
    var cpu: Double?   // percent of one core; nil until there are two measurements

    var memoryText: String {
        let megabytes = Double(memory) / 1_048_576
        return megabytes < 1000 ? "\(max(1, Int(megabytes.rounded()))) MB" : String(format: "%.1f GB", megabytes / 1024)
    }
    var cpuText: String { cpu.map { "\(Int($0.rounded()))%" } ?? "" }
}

/// Measures servers together with the processes they started. CPU is the average since the previous measurement.
struct UsageMeter {
    private var previous: [ProcessID: UInt64] = [:]
    private var previousTime: UInt64 = 0

    mutating func measure(_ targets: Set<ProcessID>) -> [ProcessID: Usage] {
        let processes = PortScanner.processes()
        let alive = targets.filter { processes[$0.pid]?.id == $0 }
        let ids = Dictionary(uniqueKeysWithValues: alive.map { ($0.pid, $0) })
        let owners = Self.owners(parents: processes.mapValues(\.parent), targets: Set(ids.keys))

        // Both times are in the same unit (mach ticks), so their ratio needs no conversion.
        let now = mach_absolute_time(), elapsed = Double(now - previousTime)
        var usage: [ProcessID: Usage] = [:], times: [ProcessID: UInt64] = [:]
        for (pid, owner) in owners {
            guard let id = processes[pid]?.id, let target = ids[owner], let used = Self.resources(of: pid) else { continue }
            times[id] = used.time
            var total = usage[target] ?? Usage(memory: 0, cpu: previous[target] == nil ? nil : 0)
            total.memory += used.memory
            if let before = previous[id], used.time > before { total.cpu? += Double(used.time - before) / elapsed * 100 }
            usage[target] = total
        }
        previous = times
        previousTime = now
        return usage
    }

    /// Which target each process belongs to: itself, or the nearest one above it.
    static func owners(parents: [pid_t: pid_t], targets: Set<pid_t>) -> [pid_t: pid_t] {
        var owners: [pid_t: pid_t] = [:]
        for pid in parents.keys {
            var current = pid, steps = 0
            while !targets.contains(current), let parent = parents[current], steps < 100 {
                current = parent
                steps += 1
            }
            if targets.contains(current) { owners[pid] = current }
        }
        return owners
    }

    private static func resources(of pid: pid_t) -> (memory: UInt64, time: UInt64)? {
        var info = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        return result == 0 ? (info.ri_phys_footprint, info.ri_user_time + info.ri_system_time) : nil
    }
}
