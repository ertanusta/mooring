import AppKit
import ServiceManagement

/// The menu bar icon and its menu. Scans only when the menu opens, or while something is being stopped.
@MainActor
final class PortMenu: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let menu = NSMenu()
    private var shown: [Entry] = []
    private var stopper = Stopper()
    private var timer: Timer?
    private var usageTimer: Timer?
    private var meter = UsageMeter()
    private var usage: [ProcessID: Usage] = [:]

    private let currentRows: () -> [PortRow]
    private let openURL: (URL) -> Void

    private struct Entry: Equatable { let row: PortRow, state: StopState, forgotten: Bool }

    init(rows: @escaping () -> [PortRow], openURL: @escaping (URL) -> Void = { NSWorkspace.shared.open($0) }) {
        currentRows = rows
        self.openURL = openURL
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem.button?.image = .bollard()
        statusItem.button?.imagePosition = .imageLeading
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
        rebuild(with: scan())
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        meter = UsageMeter()
        rebuild(with: scan())
        measureUsage()
    }

    func menuWillOpen(_ menu: NSMenu) {
        watchIfStopping()
        usageTimer?.invalidate()
        usageTimer = every(1) { $0.measureUsage() }
    }

    /// Runs on the common modes, which include the one an open menu uses.
    private func every(_ seconds: TimeInterval, _ action: @escaping @MainActor (PortMenu) -> Void) -> Timer {
        let timer = Timer(timeInterval: seconds, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { if let self { action(self) } }
        }
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    private func measureUsage() {
        usage = meter.measure(Set(shown.filter { $0.row.project != nil }.flatMap(\.row.targets)))
        showUsage()
    }

    private func showUsage() {
        for case let view as RowView in menu.items.map(\.view) {
            let parts = view.row.targets.compactMap { usage[$0] }
            view.usage = parts.dropFirst().reduce(parts.first) { sum, part in
                Usage(memory: sum!.memory + part.memory, cpu: sum!.cpu.flatMap { a in part.cpu.map { a + $0 } })
            }
        }
    }

    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) { highlight(item) }

    private func highlight(_ item: NSMenuItem?) {
        for other in menu.items { (other.view as? RowView)?.highlighted = other === item }
    }

    func menuDidClose(_ menu: NSMenu) {
        highlight(nil)
        timer?.invalidate()
        timer = nil
        usageTimer?.invalidate()
        usageTimer = nil
    }

    private func scan() -> [Entry] {
        let now = Date()
        return currentRows().map {
            Entry(row: $0, state: stopper.state(of: $0.targets, now: now), forgotten: $0.isForgotten(now: now))
        }
    }

    private func rebuild(with entries: [Entry]) {
        shown = entries
        let projects = entries.filter { $0.row.project != nil }
        let others = entries.filter { $0.row.project == nil }
        statusItem.button?.title = projects.isEmpty ? "" : " \(projects.count)"

        menu.removeAllItems()
        if projects.isEmpty { menu.addItem(note("No projects are listening")) }
        projects.filter { !$0.forgotten }.forEach { menu.addItem(item(for: $0)) }

        let forgotten = projects.filter(\.forgotten)
        if !forgotten.isEmpty {
            if forgotten.count < projects.count { menu.addItem(.separator()) }
            let header = NSMenuItem()
            header.isEnabled = false
            let running = forgotten.filter { $0.state == .running }
            header.view = HeaderView(title: "Forgotten", action: "Stop All",
                                     run: running.isEmpty ? nil : { [weak self] in self?.stop(running) })
            menu.addItem(header)
            forgotten.forEach { menu.addItem(item(for: $0)) }
        }
        if !others.isEmpty { menu.addItem(.separator()) }
        others.forEach { menu.addItem(item(for: $0)) }

        menu.addItem(.separator())
        let login = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate), keyEquivalent: "q"))
    }

    private func note(_ text: String) -> NSMenuItem {
        let item = NSMenuItem(title: text, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func item(for entry: Entry) -> NSMenuItem {
        let item = NSMenuItem()
        let row = entry.row
        item.view = RowView(row: row, state: entry.state,
                            open: { [weak self] in
                                self?.menu.cancelTracking()
                                self?.openURL(row.url)
                            },
                            stop: { [weak self] in self?.stop([entry]) })
        return item
    }

    private func stop(_ entries: [Entry]) {
        var sent = true
        for entry in entries {
            let ok = entry.state == .needsForce
                ? stopper.forceQuit(entry.row.targets)
                : stopper.stop(entry.row.targets, now: Date())
            sent = sent && ok
        }
        if !sent { NSSound.beep() }
        // Not now: rebuilding removes the button whose click is still being handled.
        RunLoop.main.perform(inModes: [.common]) { MainActor.assumeIsolated { self.refresh() } }
    }

    private func refresh() {
        let entries = scan()
        if entries != shown {
            rebuild(with: entries)
            showUsage()
        }
        watchIfStopping()
    }

    /// Looks again twice a second, only while the menu is open and a process is on its way out.
    private func watchIfStopping() {
        let stopping = shown.contains { $0.state != .running }
        if stopping, timer == nil {
            timer = every(0.5) { $0.refresh() }
        } else if !stopping {
            timer?.invalidate()
            timer = nil
        }
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
            if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            NSAlert(error: error).runModal()
        }
    }
}
