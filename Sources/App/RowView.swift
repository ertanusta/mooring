import AppKit

/// A menu row with its own ✕, which a plain NSMenuItem cannot have.
final class RowView: NSView {
    private let open: () -> Void
    private let stop: () -> Void
    private var hovered = false { didSet { needsDisplay = true; updateColors() } }
    private let labels: [(field: NSTextField, color: NSColor)]
    private var button: NSButton?

    init(row: PortRow, state: StopState, open: @escaping () -> Void, stop: @escaping () -> Void) {
        self.open = open
        self.stop = stop
        let isProject = row.project != nil
        let size = NSFont.menuFont(ofSize: 0).pointSize

        func label(_ text: String, _ font: NSFont, _ color: NSColor, x: CGFloat, width: CGFloat) -> (NSTextField, NSColor) {
            let field = NSTextField(labelWithString: text)
            field.font = font
            field.lineBreakMode = .byTruncatingTail
            field.frame = NSRect(x: x, y: 3, width: width, height: 18)
            return (field, color)
        }
        let main: NSColor = isProject ? .labelColor : .secondaryLabelColor
        let faint: NSColor = isProject ? .secondaryLabelColor : .secondaryLabelColor
        let force = state == .needsForce
        labels = [
            label(String(row.port), .monospacedDigitSystemFont(ofSize: size, weight: .regular), faint, x: 14, width: 48),
            label(row.project ?? row.processName, .systemFont(ofSize: size, weight: isProject ? .medium : .regular), main,
                  x: 66, width: isProject ? 138 : 240),
            label(isProject ? (state == .stopping ? "stopping…" : row.processName) : "",
                  .systemFont(ofSize: size - 1), faint, x: 210, width: force ? 14 : 72),
        ]
        super.init(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        autoresizingMask = .width
        labels.forEach { addSubview($0.field) }
        labels[2].field.isHidden = force

        if isProject, state != .stopping {
            let button = NSButton(title: force ? "Force Quit" : "", target: self, action: #selector(stopClicked))
            button.isBordered = false
            if force {
                button.font = .systemFont(ofSize: size - 1, weight: .medium)
                button.contentTintColor = .systemRed
                button.alignment = .right
                button.frame = NSRect(x: 216, y: 2, width: 90, height: 20)
            } else {
                button.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: nil)?
                    .withSymbolConfiguration(.init(pointSize: 10, weight: .semibold))
                button.frame = NSRect(x: 288, y: 2, width: 22, height: 20)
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
        setAccessibilityLabel("Port \(row.port), \(row.project ?? row.processName)")
        updateColors()
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    private func updateColors() {
        for (field, color) in labels { field.textColor = hovered ? .selectedMenuItemTextColor : color }
        if button?.title == "" { button?.contentTintColor = hovered ? .selectedMenuItemTextColor : .secondaryLabelColor }
        else { button?.contentTintColor = hovered ? .selectedMenuItemTextColor : .systemRed }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard hovered else { return }
        NSColor.selectedContentBackgroundColor.setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 5, dy: 0), xRadius: 5, yRadius: 5).fill()
    }

    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { open() }
    }
    override func accessibilityPerformPress() -> Bool { open(); return true }
    @objc private func stopClicked() { stop() }
}
