import AppKit
import Testing

/// Drives the real menu and its views, without opening it on screen.
@MainActor @Suite(.serialized)
struct PortMenuTests {
    final class Box { var rows: [PortRow] = []; var opened: [URL] = [] }
    let box = Box()
    let ports: PortMenu

    init() {
        _ = NSApplication.shared
        let box = box
        ports = PortMenu(rows: { box.rows.filter { row in
            row.targets.isEmpty || row.targets.contains { PortScanner.identity(of: $0.pid) == $0 }
        } }, openURL: { box.opened.append($0) })
        ports.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
    }

    func row(_ port: UInt16, project: String? = "shop", name: String = "node", days: Double = 0,
             targets: [ProcessID] = [], container: String? = nil) -> PortRow {
        PortRow(port: port, address: nil, project: project, processName: name, targets: targets,
                started: Date(timeIntervalSinceNow: -days * 86_400 - 1), container: container)
    }

    func show(_ rows: [PortRow]) {
        box.rows = rows
        ports.menuNeedsUpdate(ports.menu)
        ports.menuWillOpen(ports.menu)
    }

    func texts(_ view: NSView?) -> [String] {
        (view?.subviews ?? []).compactMap { $0 as? NSTextField }.map(\.stringValue).filter { !$0.isEmpty }
    }
    func button(_ view: NSView?) -> NSButton? { view?.subviews.compactMap { $0 as? NSButton }.first }
    func view(_ port: Int) -> NSView? { ports.menu.items.map(\.view).first { texts($0).first == String(port) } ?? nil }
    var header: NSView? { ports.menu.items.compactMap { $0.view as? HeaderView }.first }

    /// The menu refreshes itself on the run loop, as it does while it is open.
    func wait(_ seconds: TimeInterval = 5, until done: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while !done(), Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
        return done()
    }

    @Test func showsProjectsThenForgottenThenContainers() {
        show([row(3000), row(8010, project: "old", days: 50),
              row(5432, project: nil, name: "OrbStack", container: "shop · db"), row(7000, project: nil, name: "ControlCenter")])
        let lines = ports.menu.items.map { $0.isSeparatorItem ? ["-"] : $0.view.map(texts) ?? [$0.title] }
        #expect(lines == [["3000", "shop", "node", "now"], ["-"], ["Forgotten"], ["8010", "old", "node", "50d"], ["-"],
                          ["5432", "shop · db", "OrbStack"], ["-"], ["Other Ports"], ["Open at Login"], ["Quit"]])
        #expect(button(view(3000)) != nil)
        #expect(button(view(5432)) == nil)

        let others = ports.menu.items.first { $0.title == "Other Ports" }?.submenu
        #expect(others?.items.map { texts($0.view) } == [["7000", "ControlCenter"]])
        #expect(button(others?.items.first?.view) == nil)
    }

    @Test func saysSoWhenNothingIsListening() {
        show([])
        #expect(ports.menu.items.first?.title == "No projects are listening")
        #expect(header == nil)
    }

    @Test func hasNoSubmenuWithoutOtherPorts() {
        show([row(3000)])
        #expect(!ports.menu.items.contains { $0.title == "Other Ports" })
    }

    @Test func openingTheSubmenuKeepsTheMenuAsItIs() throws {
        show([row(3000), row(7000, project: nil, name: "ControlCenter")])
        let items = ports.menu.items
        let others = try #require(items.first { $0.title == "Other Ports" }?.submenu)
        ports.menuNeedsUpdate(others)
        ports.menuWillOpen(others)
        ports.menu(others, willHighlight: others.items[0])
        #expect((others.items[0].view as? RowView)?.highlighted == true)
        ports.menuDidClose(others)
        #expect((others.items[0].view as? RowView)?.highlighted == false)
        #expect(ports.menu.items == items)
        box.rows = [row(3000)]
        #expect(wait(3) { !ports.menu.items.contains { $0.title == "Other Ports" } }) // still being watched
    }

    @Test func aPortThatClosesLeavesTheOpenMenu() throws {
        let (p, id) = try spawn("echo ok; while :; do sleep 0.1; done")
        defer { cleanUp(p) }
        show([row(3000, targets: [id]), row(3001)])
        ports.menu(ports.menu, willHighlight: ports.menu.items[1])
        cleanUp(p)
        #expect(wait(3) { view(3000) == nil })
        #expect((view(3001) as? RowView)?.highlighted == true) // the pointer has not moved
    }

    @Test func highlightsOneRowAtATime() {
        show([row(3000), row(3001), row(3002)])
        func lit() -> [Int] { ports.menu.items.indices.filter { (ports.menu.items[$0].view as? RowView)?.highlighted == true } }
        for i in 0..<3 {
            ports.menu(ports.menu, willHighlight: ports.menu.items[i])
            #expect(lit() == [i])
        }
        ports.menu(ports.menu, willHighlight: nil)
        #expect(lit().isEmpty)
    }

    @Test func clickingARowOpensItOnce() throws {
        show([row(3000)])
        let up = try #require(NSEvent.mouseEvent(with: .leftMouseUp, location: NSPoint(x: 100, y: 12), modifierFlags: [], timestamp: 0,
                                                 windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 0))
        view(3000)?.mouseUp(with: up)
        #expect(box.opened.map(\.absoluteString) == ["http://localhost:3000"])
    }

    @Test func stopButtonStopsOnlyItsOwnServer() throws {
        let (a, idA) = try spawn("echo ok; while :; do sleep 0.1; done")
        let (b, idB) = try spawn("echo ok; while :; do sleep 0.1; done")
        defer { cleanUp(a); cleanUp(b) }
        show([row(3000, targets: [idA]), row(3001, targets: [idB])])
        button(view(3000))?.performClick(nil)
        #expect(wait { view(3000) == nil })
        #expect(b.isRunning)
        #expect(view(3001) != nil)
    }

    @Test func stopAllStopsForgottenServersAndOffersForceQuit() throws {
        let (polite, idA) = try spawn("echo ok; while :; do sleep 0.1; done")
        let (stubborn, idB) = try spawn("trap '' TERM; echo ok; while :; do sleep 0.1; done")
        let (recent, idC) = try spawn("echo ok; while :; do sleep 0.1; done")
        defer { [polite, stubborn, recent].forEach(cleanUp) }
        show([row(3000, targets: [idC]), row(3001, days: 9, targets: [idA]), row(3002, days: 9, targets: [idB])])

        button(header)?.performClick(nil)
        #expect(wait { view(3001) == nil && texts(view(3002)).contains("stopping…") })
        #expect(button(header) == nil)
        #expect(wait { button(view(3002))?.title == "Force Quit" })
        #expect(stubborn.isRunning)
        button(view(3002))?.performClick(nil)
        #expect(wait { view(3002) == nil })
        #expect(header == nil)
        #expect(recent.isRunning)
    }

    @Test func showsMemoryAtOnceAndCPUWhileOpen() throws {
        let (p, id) = try spawn("echo ok; while :; do :; done")
        defer { cleanUp(p) }
        show([row(3000, targets: [id])])
        #expect(texts(view(3000)).contains { $0.hasSuffix(" MB") })
        #expect(!texts(view(3000)).contains { $0.hasSuffix("%") })
        #expect(wait { texts(view(3000)).contains { $0.hasSuffix("%") && $0 != "0%" } })
        ports.menuDidClose(ports.menu)
        show([row(3000, targets: [id])])
        #expect(!texts(view(3000)).contains { $0.hasSuffix("%") }) // an old measurement is not shown again
    }
}
