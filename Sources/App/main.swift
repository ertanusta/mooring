import AppKit

let home = FileManager.default.homeDirectoryForCurrentUser.path

if CommandLine.arguments.contains("--list") {
    for row in PortRow.rows(from: PortScanner.scan(), home: home) {
        print(row.port, row.project ?? "-", row.processName, row.targets.map { String($0.pid) }.joined(separator: ","), separator: "\t")
    }
} else {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let menu = PortMenu()
    app.delegate = menu
    app.run()
}
