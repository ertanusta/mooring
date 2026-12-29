import Foundation

/// One line in the menu: a server on a port, however many sockets and workers it uses.
struct PortRow: Equatable {
    let port: UInt16
    let address: String?
    let project: String?
    let processName: String
    /// The processes to signal. Workers are left out, because their parent stops them.
    let targets: [ProcessID]
    let started: Date
    /// "project · service" when a container is behind the port.
    var container: String?

    /// A project's server that has been running for more than 3 days.
    func isForgotten(now: Date) -> Bool {
        project != nil && processName != "claude" && now.timeIntervalSince(started) > 3 * 86_400
    }

    var url: URL {
        let host = address.map { $0.contains(":") ? "[\($0)]" : $0 } ?? "localhost"
        return URL(string: "http://\(host):\(port)")!
    }

    /// "OrbStack" for any program inside OrbStack.app, however deep.
    private static func appName(_ executable: String) -> String? {
        executable.split(separator: "/").first { $0.hasSuffix(".app") }.map { String($0.dropLast(4)) }
    }

    static func rows(from listeners: [Listener], home: String) -> [PortRow] {
        struct Key: Hashable { let port: UInt16, project: String?, name: String }
        let groups = Dictionary(grouping: listeners) { l in
            let project = ProjectResolver.project(cwd: l.workingDirectory, executable: l.executable, home: home)
            let file = (l.executable as NSString).lastPathComponent
            return Key(port: l.port, project: project, name: project == nil ? appName(l.executable) ?? file : file)
        }
        return groups.map { key, members in
            let pids = Set(members.map(\.process.pid))
            let roots = Set(members.filter { !pids.contains($0.parentPID) }.map(\.process))
            return PortRow(port: key.port,
                           address: members.contains { $0.address == nil } ? nil : members.compactMap(\.address).min(),
                           project: key.project, processName: key.name,
                           targets: roots.sorted { $0.pid < $1.pid },
                           started: Date(timeIntervalSince1970: Double(members.map(\.process.startTime).min()!) / 1_000_000))
        }.sorted {
            if ($0.project == nil) != ($1.project == nil) { return $0.project != nil }
            return ($0.port, $0.project ?? "", $0.processName) < ($1.port, $1.project ?? "", $1.processName)
        }
    }
}
