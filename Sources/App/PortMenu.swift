import AppKit
import ServiceManagement

/// The menu bar icon and its menu. Looks at ports only when the menu opens and while it is open.
@MainActor
final class PortMenu: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let menu = NSMenu()
    private var shown: [Entry] = []
    private var stopper = Stopper()
    private var timer: Timer?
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
        guard menu === self.menu else { return } // "Other Ports" is filled together with the menu
        meter = UsageMeter()
        rebuild(with: scan())
        measureUsage()
    }

    func menuWillOpen(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        timer?.invalidate()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refresh()
                self?.measureUsage()
            }
        }
        RunLoop.main.add(timer, forMode: .common) // the common modes include the one an open menu uses
        self.timer = timer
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

    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) { highlight(item, in: menu) }

    private func highlight(_ item: NSMenuItem?, in menu: NSMenu) {
        for other in menu.items { (other.view as? RowView)?.highlighted = other === item }
    }

    func menuDidClose(_ menu: NSMenu) {
        highlight(nil, in: menu)
        guard menu === self.menu else { return }
        timer?.invalidate()
        timer = nil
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
        let containers = entries.filter { $0.row.container != nil }
        let others = entries.filter { $0.row.project == nil && $0.row.container == nil }
        let highlighted = menu.items.lazy.compactMap { $0.view as? RowView }.first(where: \.highlighted)?.row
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
        if !containers.isEmpty { menu.addItem(.separator()) }
        containers.forEach { menu.addItem(item(for: $0)) }
        if let highlighted {
            highlight(menu.items.first { ($0.view as? RowView)?.row.targets == highlighted.targets
                && ($0.view as? RowView)?.row.port == highlighted.port }, in: menu)
        }

        menu.addItem(.separator())
        if !others.isEmpty {
            let more = NSMenuItem(title: "Other Ports", action: nil, keyEquivalent: "")
            let submenu = NSMenu()
            submenu.autoenablesItems = false
            submenu.delegate = self
            others.forEach { submenu.addItem(item(for: $0)) }
            more.submenu = submenu
            menu.addItem(more)
        }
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
        // Then once more, because most servers are gone within a moment.
        for delay in [0, 0.3] {
            let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    private func refresh() {
        let entries = scan()
        guard entries != shown else { return }
        rebuild(with: entries)
        showUsage()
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
