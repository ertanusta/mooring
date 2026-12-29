import AppKit

/// A menu row with its own ✕, which a plain NSMenuItem cannot have.
final class RowView: NSView {
    static let width: CGFloat = 480

    private let open: () -> Void
    private let stop: () -> Void
    /// Set by the menu, which highlights one item at a time. Mouse-exit events can go missing while a menu is open.
    var highlighted = false { didSet { needsDisplay = true; updateColors() } }
    private let labels: [(field: NSTextField, color: NSColor)]
    private var button: NSButton?
    let row: PortRow
    /// What the server and the processes it started use now.
    var usage: Usage? {
        didSet {
            guard showsUsage else { return }
            labels[4].field.stringValue = usage?.cpuText ?? ""
            labels[5].field.stringValue = usage?.memoryText ?? ""
        }
    }
    private let showsUsage: Bool

    init(row: PortRow, state: StopState, open: @escaping () -> Void, stop: @escaping () -> Void) {
        self.row = row
        self.open = open
        self.stop = stop
        showsUsage = row.project != nil && state != .needsForce
        let isProject = row.project != nil
        let hasProcess = isProject || row.container != nil
        let size = NSFont.menuFont(ofSize: 0).pointSize

        func label(_ text: String, _ font: NSFont, _ color: NSColor, x: CGFloat, width: CGFloat) -> (NSTextField, NSColor) {
            let field = NSTextField(labelWithString: text)
            field.font = font
            field.lineBreakMode = .byTruncatingTail
            field.frame = NSRect(x: x, y: 3, width: width, height: 18)
            return (field, color)
        }
        let main: NSColor = isProject ? .labelColor : .secondaryLabelColor
        let faint = NSColor.secondaryLabelColor
        let force = state == .needsForce
        labels = [
            label(String(row.port), .monospacedDigitSystemFont(ofSize: size, weight: .regular), faint, x: 14, width: 48),
            label(row.project ?? row.container ?? row.processName, .systemFont(ofSize: size, weight: isProject ? .medium : .regular),
                  main, x: 66, width: isProject ? 160 : hasProcess ? 224 : 390),
            label(!hasProcess || force ? "" : state == .stopping ? "stopping…" : row.processName,
                  .systemFont(ofSize: size - 1), faint, x: isProject ? 230 : 294, width: isProject ? 74 : 120),
            label(isProject && !force ? Age.text(since: row.started, now: Date()) : "",
                  .monospacedDigitSystemFont(ofSize: size - 1, weight: .regular), faint, x: 410, width: 36),
            label("", .monospacedDigitSystemFont(ofSize: size - 1, weight: .regular), faint, x: 304, width: 44),
            label("", .monospacedDigitSystemFont(ofSize: size - 1, weight: .regular), faint, x: 348, width: 62),
        ]
        super.init(frame: NSRect(x: 0, y: 0, width: RowView.width, height: 24))
        autoresizingMask = .width
        labels.forEach { addSubview($0.field) }
        labels[3...].forEach { $0.field.alignment = .right }

        if isProject, state != .stopping {
            let button = NSButton(title: force ? "Force Quit" : "", target: self, action: #selector(stopClicked))
            button.isBordered = false
            if force {
                button.font = .systemFont(ofSize: size - 1, weight: .medium)
                button.contentTintColor = .systemRed
                button.alignment = .right
                button.frame = NSRect(x: 364, y: 2, width: 100, height: 20)
            } else {
                button.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: nil)?
                    .withSymbolConfiguration(.init(pointSize: 10, weight: .semibold))
                button.frame = NSRect(x: 448, y: 2, width: 22, height: 20)
            }
            button.autoresizingMask = .minXMargin
            let title = "\(force ? "Force quit" : "Stop") \(row.processName) on port \(row.port)"
            button.toolTip = title
            button.setAccessibilityLabel(title)
            addSubview(button)
            self.button = button
        }
        toolTip = "Open \(row.url.absoluteString)"
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Port \(row.port), \(row.project ?? row.container ?? row.processName)")
        updateColors()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    private func updateColors() {
        for (field, color) in labels { field.textColor = highlighted ? .selectedMenuItemTextColor : color }
        if button?.title == "" { button?.contentTintColor = highlighted ? .selectedMenuItemTextColor : .secondaryLabelColor }
        else { button?.contentTintColor = highlighted ? .selectedMenuItemTextColor : .systemRed }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard highlighted else { return }
        NSColor.selectedContentBackgroundColor.setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 5, dy: 0), xRadius: 5, yRadius: 5).fill()
    }

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { open() }
    }
    override func accessibilityPerformPress() -> Bool { open(); return true }
    @objc private func stopClicked() { stop() }
}

/// A section title with a button on the right that keeps the menu open.
final class HeaderView: NSView {
    private let run: (() -> Void)?

    init(title: String, action: String, run: (() -> Void)?) {
        self.run = run
        super.init(frame: NSRect(x: 0, y: 0, width: RowView.width, height: 22))
        autoresizingMask = .width
        let font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
        let label = NSTextField(labelWithString: title)
        label.font = font
        label.textColor = .secondaryLabelColor
        label.frame = NSRect(x: 14, y: 3, width: 200, height: 15)
        addSubview(label)
        guard run != nil else { return }
        let button = NSButton(title: action, target: self, action: #selector(clicked))
        button.isBordered = false
        button.font = font
        button.contentTintColor = .controlAccentColor
        button.alignment = .right
        button.frame = NSRect(x: 364, y: 1, width: 100, height: 19)
        button.autoresizingMask = .minXMargin
        addSubview(button)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    @objc private func clicked() { run?() }
}
