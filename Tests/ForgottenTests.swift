import Foundation
import Testing

struct ForgottenTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let day = 86_400.0

    func row(age: TimeInterval, cwd: String = "/Users/me/shop", exe: String = "/bin/node") -> PortRow {
        let start = UInt64((now.timeIntervalSince1970 - age) * 1_000_000)
        return PortRow.rows(from: [Listener(port: 3000, address: nil, process: ProcessID(pid: 5, startTime: start),
                                            parentPID: 1, executable: exe, workingDirectory: cwd)], home: "/Users/me")[0]
    }

    @Test func projectsAreForgottenAfterThreeDays() {
        #expect(!row(age: 3 * day - 1).isForgotten(now: now))
        #expect(row(age: 3 * day + 1).isForgotten(now: now))
    }
    @Test func servicesAndClaudeSessionsAreNeverForgotten() {
        #expect(!row(age: 50 * day, cwd: "/").isForgotten(now: now))
        #expect(!row(age: 50 * day, exe: "/Users/me/.local/bin/claude").isForgotten(now: now))
    }
    @Test func agesAreShort() {
        func text(_ s: TimeInterval) -> String { Age.text(since: now.addingTimeInterval(-s), now: now) }
        #expect(text(-5) == "now")
        #expect(text(59) == "now")
        #expect(text(5 * 60) == "5m")
        #expect(text(7199) == "1h")
        #expect(text(7200) == "2h")
        #expect(text(day) == "1d")
        #expect(text(51.5 * day) == "51d")
    }
}

struct ContainersTests {
    let json = Data("""
    [{"Names":["/shop-postgres-1"],"Labels":{"com.docker.compose.project":"shop","com.docker.compose.service":"postgres"},
      "Ports":[{"IP":"0.0.0.0","PrivatePort":5432,"PublicPort":5432,"Type":"tcp"},{"IP":"::","PrivatePort":5432,"PublicPort":5432,"Type":"tcp"},
               {"PrivatePort":9000,"Type":"tcp"},{"PrivatePort":53,"PublicPort":5353,"Type":"udp"}]},
     {"Names":["/mailpit"],"Labels":null,"Ports":[{"PrivatePort":8025,"PublicPort":8025,"Type":"tcp"}]}]
    """.utf8)

    @Test func readsComposeAndPlainNames() {
        #expect(Containers.names(fromJSON: json) == [5432: "shop · postgres", 8025: "mailpit"])
    }
    @Test func ignoresUnexpectedAnswers() {
        #expect(Containers.names(fromJSON: Data("{\"message\":\"error\"}".utf8)).isEmpty)
        #expect(Containers.names(fromJSON: Data()).isEmpty)
    }
    @Test func readsPlainAndChunkedAnswers() {
        func body(_ text: String) -> String? { Containers.body(ofResponse: Data(text.utf8)).map { String(decoding: $0, as: UTF8.self) } }
        #expect(body("HTTP/1.0 200 OK\r\nServer: x\r\n\r\n[1]") == "[1]")
        // OrbStack answers in chunks even to HTTP/1.0.
        #expect(body("HTTP/1.1 200 OK\r\ntransfer-encoding: chunked\r\n\r\n3\r\n[1,\r\nA;x=y\r\n2222222222\r\n1\r\n]\r\n0\r\n\r\n") == "[1,2222222222]")
        #expect(body("HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\nFF\r\nshort") == nil)
        #expect(body("HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n-1\r\nx") == nil)
        #expect(body("HTTP/1.1 500 Error\r\n\r\n[1]") == nil)
        #expect(body("") == nil)
    }
    @Test func namesOnlyDockerRowsAndPutsThemBeforeServices() {
        let orb = "/Applications/OrbStack.app/Contents/MacOS/OrbStack"
        let rows = PortRow.rows(from: [listener(80, pid: 1, exe: "/usr/sbin/httpd", cwd: "/"), listener(5432, pid: 2, exe: orb, cwd: "/"),
                                       listener(8025, pid: 3), listener(32222, pid: 2, exe: orb, cwd: "/")], home: "/Users/me")
            .namingContainers { [5432: "shop · postgres", 8025: "mailpit", 80: "x"] }
        #expect(rows.map(\.port) == [8025, 5432, 80, 32222])
        #expect(rows.map(\.container) == [nil, "shop · postgres", nil, nil])
    }
    @Test func doesNotAskDockerWithoutDockerRows() {
        _ = PortRow.rows(from: [listener(3000, pid: 1)], home: "/Users/me").namingContainers {
            Issue.record("asked")
            return [:]
        }
    }
    @Test func givesUpOnASilentSocket() {
        let path = NSTemporaryDirectory() + "m\(getpid()).sock"
        defer { unlink(path) }
        let fd = Containers.unixSocket(path) { bind($0, $1, $2) }
        #expect(fd != nil)
        guard let fd else { return }
        defer { close(fd) }
        #expect(listen(fd, 1) == 0)
        let start = Date()
        #expect(Containers.get(socket: path) == nil)
        #expect(Date().timeIntervalSince(start) < 1)
    }
}
