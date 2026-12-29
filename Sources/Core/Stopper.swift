import Darwin
import Foundation

enum StopState: Equatable { case running, stopping, needsForce }

/// Stops processes politely first, and remembers which ones did not listen.
struct Stopper {
    static let patience: TimeInterval = 3
    private var asked: [ProcessID: Date] = [:]

    /// Sends SIGTERM. Returns false if nothing could be signalled.
    mutating func stop(_ targets: [ProcessID], now: Date) -> Bool {
        asked = asked.filter { Self.isAlive($0.key) }
        let sent = targets.filter { Self.signal($0, SIGTERM) }
        for target in sent { asked[target] = now }
        return !sent.isEmpty
    }

    func forceQuit(_ targets: [ProcessID]) -> Bool {
        !targets.filter { Self.signal($0, SIGKILL) }.isEmpty
    }

    func state(of targets: [ProcessID], now: Date) -> StopState {
        guard let first = targets.compactMap({ asked[$0] }).min() else { return .running }
        return now.timeIntervalSince(first) >= Self.patience ? .needsForce : .stopping
    }

    private static func isAlive(_ id: ProcessID) -> Bool { PortScanner.identity(of: id.pid) == id }

    private static func signal(_ id: ProcessID, _ number: Int32) -> Bool {
        isAlive(id) && kill(id.pid, number) == 0
    }
}
