import AppKit

let home = FileManager.default.homeDirectoryForCurrentUser.path

func currentRows() -> [PortRow] {
    PortRow.rows(from: PortScanner.scan(), home: home).namingContainers { Containers.running(home: home) }
}

if CommandLine.arguments.contains("--list") {
    for row in currentRows() {
        print(row.port, row.project ?? "-", row.container ?? row.processName, Age.text(since: row.started, now: Date()),
              row.targets.map { String($0.pid) }.joined(separator: ","), separator: "\t")
    }
} else {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let menu = PortMenu(rows: currentRows)
    app.delegate = menu
    app.run()
}
