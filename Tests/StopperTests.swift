import Foundation
import Testing

struct StopperTests {
    func spawn(_ script: String) throws -> (Process, ProcessID) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", script]
        let out = Pipe()
        p.standardOutput = out
        try p.run()
        _ = out.fileHandleForReading.readData(ofLength: 3) // the script is ready
        guard let id = PortScanner.identity(of: p.processIdentifier) else {
            cleanUp(p)
            throw CocoaError(.featureUnsupported)
        }
        return (p, id)
    }

    func cleanUp(_ p: Process) { if p.isRunning { kill(p.processIdentifier, SIGKILL) } }

    @Test func stopsPolitely() throws {
        let (p, id) = try spawn("echo ok; while :; do sleep 0.1; done")
        defer { cleanUp(p) }
        var s = Stopper()
        #expect(s.state(of: [id], now: Date()) == .running)
        let sent = s.stop([id], now: Date())
        try #require(sent)
        p.waitUntilExit()
        #expect(p.terminationReason == .uncaughtSignal && p.terminationStatus == SIGTERM)
    }

    @Test func offersForceQuitAfterThreeSeconds() throws {
        let (p, id) = try spawn("trap '' TERM; echo ok; while :; do sleep 0.1; done")
        defer { cleanUp(p) }
        var s = Stopper()
        let t = Date()
        let sent = s.stop([id], now: t)
        try #require(sent)
        #expect(s.state(of: [id], now: t.addingTimeInterval(2.9)) == .stopping)
        #expect(s.state(of: [id], now: t.addingTimeInterval(3)) == .needsForce)
        #expect(p.isRunning)
        try #require(s.forceQuit([id]))
        p.waitUntilExit()
        #expect(p.terminationStatus == SIGKILL)
    }

    @Test func neverSignalsAReusedProcessID() throws {
        let (p, id) = try spawn("echo ok; while :; do sleep 0.1; done")
        defer { cleanUp(p) }
        var s = Stopper()
        let old = ProcessID(pid: id.pid, startTime: id.startTime - 1)
        let sent = s.stop([old], now: Date())
        #expect(!sent)
        #expect(!s.forceQuit([old]))
        Thread.sleep(forTimeInterval: 0.3)
        #expect(p.isRunning)
    }
}
