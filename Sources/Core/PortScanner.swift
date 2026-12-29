import Darwin
import Foundation

/// A process ID with its start time, so that a reused ID is never mistaken for the old process.
struct ProcessID: Hashable {
    let pid: pid_t
    let startTime: UInt64 // microseconds since 1970
}

struct Listener {
    let port: UInt16
    let address: String? // nil when localhost reaches it
    let process: ProcessID
    let parentPID: pid_t
    let executable: String
    let workingDirectory: String
}

/// Reads listening TCP sockets straight from the kernel with libproc, without running lsof.
/// Without root, macOS only answers for the current user's processes.
enum PortScanner {
    static func scan() -> [Listener] { pids().flatMap(listeners) }

    /// The current user's processes, with their parents.
    static func processes() -> [pid_t: (id: ProcessID, parent: pid_t)] {
        var result: [pid_t: (id: ProcessID, parent: pid_t)] = [:]
        for pid in pids() {
            if let info = info(of: pid) { result[pid] = (identity(pid, info), pid_t(info.pbi_ppid)) }
        }
        return result
    }

    private static func pids() -> [pid_t] {
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        return pids.prefix(max(0, Int(count))).filter { $0 > 0 }
    }

    static func identity(of pid: pid_t) -> ProcessID? { info(of: pid).map { identity(pid, $0) } }

    private static func identity(_ pid: pid_t, _ info: proc_bsdinfo) -> ProcessID {
        ProcessID(pid: pid, startTime: info.pbi_start_tvsec * 1_000_000 + info.pbi_start_tvusec)
    }

    private static func info(of pid: pid_t) -> proc_bsdinfo? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size, info.pbi_status != UInt32(SZOMB) else { return nil }
        return info
    }

    private static func listeners(of pid: pid_t) -> [Listener] {
        let sockets = listeningSockets(of: pid)
        guard !sockets.isEmpty, let info = info(of: pid) else { return [] }
        let executable = path(of: pid), folder = workingDirectory(of: pid)
        return sockets.map {
            Listener(port: $0.port, address: $0.address, process: identity(pid, info),
                     parentPID: pid_t(info.pbi_ppid), executable: executable, workingDirectory: folder)
        }
    }

    private static func listeningSockets(of pid: pid_t) -> [(port: UInt16, address: String?)] {
        let stride = MemoryLayout<proc_fdinfo>.stride
        let needed = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard needed > 0 else { return [] }
        var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(needed) / stride + 16)
        let used = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fds, Int32(fds.count * stride))
        guard used > 0 else { return [] }

        return fds.prefix(Int(used) / stride).compactMap { fd in
            guard fd.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) else { return nil }
            var socket = socket_fdinfo()
            let size = Int32(MemoryLayout<socket_fdinfo>.size)
            guard proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDSOCKETINFO, &socket, size) == size,
                  Int(socket.psi.soi_kind) == Int(SOCKINFO_TCP) else { return nil }
            let tcp = socket.psi.soi_proto.pri_tcp
            guard tcp.tcpsi_state == TSI_S_LISTEN else { return nil }
            let port = UInt16(truncatingIfNeeded: tcp.tcpsi_ini.insi_lport).byteSwapped
            return port == 0 ? nil : (port, address(of: tcp.tcpsi_ini))
        }
    }

    private static func address(of socket: in_sockinfo) -> String? {
        var text = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
        if Int32(socket.insi_vflag) & INI_IPV4 != 0 {
            var v4 = socket.insi_laddr.ina_46.i46a_addr4
            inet_ntop(AF_INET, &v4, &text, socklen_t(text.count))
        } else {
            var v6 = socket.insi_laddr.ina_6
            inet_ntop(AF_INET6, &v6, &text, socklen_t(text.count))
        }
        let address = string(text)
        return ["0.0.0.0", "127.0.0.1", "::", "::1", ""].contains(address) ? nil : address
    }

    private static func path(of pid: pid_t) -> String {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        return proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 || proc_name(pid, &buffer, UInt32(buffer.count)) > 0
            ? string(buffer) : "" // the name alone when the file was replaced, as after an upgrade
    }

    private static func workingDirectory(of pid: pid_t) -> String {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return "" }
        return withUnsafeBytes(of: &info.pvi_cdir.vip_path) { string(Array($0.bindMemory(to: CChar.self))) }
    }

    private static func string(_ buffer: [CChar]) -> String {
        String(decoding: buffer.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
    }
}
