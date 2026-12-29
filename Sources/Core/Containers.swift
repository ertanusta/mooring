import Darwin
import Foundation

/// Names the containers behind ports, by asking the Docker socket of OrbStack or Docker Desktop.
enum Containers {
    static let hosts: Set = ["OrbStack", "Docker"]
    private static let patience: TimeInterval = 0.3

    private struct Container: Decodable {
        struct Port: Decodable {
            let number: UInt16?, kind: String
            enum CodingKeys: String, CodingKey { case number = "PublicPort", kind = "Type" }
        }
        let names: [String], labels: [String: String]?, ports: [Port]
        enum CodingKeys: String, CodingKey { case names = "Names", labels = "Labels", ports = "Ports" }
    }

    static func running(home: String) -> [UInt16: String] {
        for path in ["\(home)/.orbstack/run/docker.sock", "\(home)/.docker/run/docker.sock", "/var/run/docker.sock"] {
            if let body = get(socket: path) { return names(fromJSON: body) }
        }
        return [:]
    }

    static func names(fromJSON data: Data) -> [UInt16: String] {
        var result: [UInt16: String] = [:]
        for container in (try? JSONDecoder().decode([Container].self, from: data)) ?? [] {
            var name = String((container.names.first ?? "").drop { $0 == "/" })
            if let project = container.labels?["com.docker.compose.project"],
               let service = container.labels?["com.docker.compose.service"] { name = "\(project) · \(service)" }
            for port in container.ports where port.kind == "tcp" {
                if let number = port.number, !name.isEmpty { result[number] = name }
            }
        }
        return result
    }

    /// The answer's body, or nil if nobody answers in time.
    static func get(socket path: String) -> Data? {
        guard let fd = unixSocket(path, { connect($0, $1, $2) }) else { return nil }
        defer { close(fd) }
        let deadline = Date().addingTimeInterval(patience)
        // HTTP/1.0, so that the server closes the connection after it.
        let request = Array("GET /containers/json HTTP/1.0\r\nHost: docker\r\n\r\n".utf8)
        guard send(fd, request, request.count, 0) == request.count else { return nil }

        var answer = Data(), chunk = [UInt8](repeating: 0, count: 16_384)
        while true {
            let left = deadline.timeIntervalSinceNow
            var waiting = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            guard left > 0, poll(&waiting, 1, Int32(left * 1000) + 1) > 0 else { return nil }
            let count = recv(fd, &chunk, chunk.count, 0)
            guard count >= 0 else { return nil }
            if count == 0 { break }
            answer.append(contentsOf: chunk[..<count])
        }
        return body(ofResponse: answer)
    }

    static func body(ofResponse response: Data) -> Data? {
        let newline = Data("\r\n".utf8)
        guard let end = response.range(of: newline + newline) else { return nil }
        let head = String(decoding: response[..<end.lowerBound], as: UTF8.self).lowercased()
        guard head.hasPrefix("http/1."), head.dropFirst(8).hasPrefix(" 200") else { return nil }
        guard head.contains("\r\ntransfer-encoding: chunked") else { return Data(response[end.upperBound...]) }

        // OrbStack answers in chunks even to HTTP/1.0.
        var rest = response[end.upperBound...], body = Data()
        while let line = rest.range(of: newline) {
            let digits = String(decoding: rest[..<line.lowerBound].prefix { $0 != UInt8(ascii: ";") }, as: UTF8.self)
            guard let size = UInt32(digits, radix: 16) else { return nil }
            if size == 0 { return body }
            rest = rest[line.upperBound...]
            guard rest.count >= Int(size) + newline.count else { return nil }
            body += rest.prefix(Int(size))
            rest = rest.dropFirst(Int(size) + newline.count)
        }
        return nil
    }

    static func unixSocket(_ path: String, _ attach: (Int32, UnsafePointer<sockaddr>, socklen_t) -> Int32) -> Int32? {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8), size = socklen_t(MemoryLayout<sockaddr_un>.size)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { attach(fd, $0, size) }
        }
        if result == 0 { return fd }
        close(fd)
        return nil
    }
}

extension [PortRow] {
    /// Fills in container names, and moves containers ahead of the other services.
    /// `lookUp` is only called when a row belongs to OrbStack or Docker Desktop.
    func namingContainers(_ lookUp: () -> [UInt16: String]) -> [PortRow] {
        func isHost(_ row: PortRow) -> Bool { row.project == nil && Containers.hosts.contains(row.processName) }
        guard contains(where: isHost) else { return self }
        let names = lookUp()
        let rows = map { row in
            var row = row
            if isHost(row) { row.container = names[row.port] }
            return row
        }
        return rows.filter { $0.project != nil } + rows.filter { $0.container != nil }
            + rows.filter { $0.project == nil && $0.container == nil }
    }
}
