import Darwin
import Foundation
import Testing

struct UsageTests {
    @Test func countsChildrenButNotAnotherServersProcesses() {
        // 10 is a server with a worker (11) and a helper's helper (13); 12 is a server started by 10.
        let parents: [pid_t: pid_t] = [10: 1, 11: 10, 12: 10, 13: 11, 14: 12, 20: 1]
        let owners = UsageMeter.owners(parents: parents, targets: [10, 12])
        #expect(owners == [10: 10, 11: 10, 13: 10, 12: 12, 14: 12])
    }

    @Test func survivesALoopInTheProcessTree() {
        #expect(UsageMeter.owners(parents: [5: 6, 6: 5], targets: [9]).isEmpty)
    }

    @Test func measuresABusyChildProcess() throws {
        let (p, id) = try spawn("trap 'kill $!; exit' TERM; (while :; do :; done) & echo ok; wait")
        defer { p.terminate(); p.waitUntilExit() }
        var meter = UsageMeter()
        let first = try #require(meter.measure([id])[id])
        #expect(first.cpu == nil) // needs two looks
        #expect(first.memory > 100_000)
        Thread.sleep(forTimeInterval: 0.6)
        let cpu = try #require(meter.measure([id])[id]?.cpu)
        #expect(cpu > 25 && cpu < 130)
    }

    @Test func anIdleProcessUsesNoCPU() throws {
        let (p, id) = try spawn("echo ok; exec sleep 20")
        defer { cleanUp(p) }
        var meter = UsageMeter()
        _ = meter.measure([id])
        Thread.sleep(forTimeInterval: 0.4)
        let cpu = try #require(meter.measure([id])[id]?.cpu)
        #expect(cpu < 5)
    }

    @Test func leavesOutProcessesThatAreGone() {
        var meter = UsageMeter()
        #expect(meter.measure([ProcessID(pid: getpid(), startTime: 1)]).isEmpty)
    }

    @Test func textIsShort() {
        func memory(_ bytes: UInt64) -> String { Usage(memory: bytes, cpu: nil).memoryText }
        #expect(memory(300_000) == "1 MB")
        #expect(memory(124 << 20) == "124 MB")
        #expect(memory(1023 << 20) == "1.0 GB")
        #expect(memory(1536 << 20) == "1.5 GB")
        func cpu(_ percent: Double?) -> String { Usage(memory: 0, cpu: percent).cpuText }
        #expect(cpu(nil) == "")
        #expect(cpu(0.4) == "0%")
        #expect(cpu(142.6) == "143%")
    }
}
