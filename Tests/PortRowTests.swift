import Darwin
import Foundation
import Testing

func listener(_ port: UInt16, pid: Int32, parent: Int32 = 1, exe: String = "/opt/homebrew/bin/node",
              cwd: String = "/Users/me/shop", address: String? = nil) -> Listener {
    Listener(port: port, address: address, process: ProcessID(pid: pid, startTime: 1), parentPID: parent,
             executable: exe, workingDirectory: cwd)
}

struct PortRowTests {
    func rows(_ l: [Listener]) -> [PortRow] { PortRow.rows(from: l, home: "/Users/me") }

    @Test func mergesIPv4AndIPv6() {
        let r = rows([listener(3000, pid: 5), listener(3000, pid: 5)])
        #expect(r.count == 1)
        #expect(r[0].project == "shop")
        #expect(r[0].processName == "node")
        #expect(r[0].targets.map(\.pid) == [5])
    }
    @Test func mergesWorkersAndTargetsTheirParent() {
        let r = rows([listener(3000, pid: 7, parent: 5), listener(3000, pid: 5), listener(3000, pid: 6, parent: 5)])
        #expect(r.count == 1)
        #expect(r[0].targets.map(\.pid) == [5])
    }
    @Test func keepsDifferentProjectsOnOnePortApart() {
        #expect(rows([listener(3000, pid: 5), listener(3000, pid: 6, cwd: "/Users/me/blog")]).count == 2)
    }
    @Test func mergesTheHelpersOfAnInstalledApp() {
        let app = "/Applications/OrbStack.app/Contents/"
        let r = rows([listener(80, pid: 5, exe: app + "Frameworks/OrbStack Helper.app/Contents/MacOS/OrbStack Helper", cwd: "/"),
                      listener(80, pid: 6, exe: app + "MacOS/Net", cwd: "/")])
        #expect(r.map(\.processName) == ["OrbStack"])
    }
    @Test func sortsProjectsFirstThenByPort() {
        let r = rows([listener(80, pid: 1, cwd: "/"), listener(8000, pid: 2), listener(3000, pid: 3)])
        #expect(r.map(\.port) == [3000, 8000, 80])
        #expect(r.last?.project == nil)
    }
    @Test func opensLocalhostOrTheSpecificAddress() {
        #expect(rows([listener(3000, pid: 5)])[0].url.absoluteString == "http://localhost:3000")
        #expect(rows([listener(3000, pid: 5, address: "100.64.0.1")])[0].url.absoluteString == "http://100.64.0.1:3000")
        #expect(rows([listener(3000, pid: 5, address: "fd00::1")])[0].url.absoluteString == "http://[fd00::1]:3000")
    }
}

struct PortScannerTests {
    @Test func findsARealListener() throws {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        defer { close(fd) }
        var a = sockaddr_in()
        a.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        a.sin_family = sa_family_t(AF_INET)
        a.sin_addr.s_addr = inet_addr("127.0.0.1")
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        withUnsafeMutablePointer(to: &a) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) { s in
                #expect(bind(fd, s, len) == 0)
                #expect(getsockname(fd, s, &len) == 0)
            }
        }
        let port = UInt16(bigEndian: a.sin_port)
        #expect(!PortScanner.scan().contains { $0.port == port && $0.process.pid == getpid() })
        #expect(listen(fd, 1) == 0)
        let found = try #require(PortScanner.scan().first { $0.port == port && $0.process.pid == getpid() })
        #expect(found.address == nil)
        #expect(found.workingDirectory == FileManager.default.currentDirectoryPath)
        #expect(found.executable.hasPrefix("/"))
    }
}
