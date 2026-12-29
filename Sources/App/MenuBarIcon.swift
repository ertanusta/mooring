import AppKit

extension NSImage {
    /// The bollard from the app icon, reduced to a shape that macOS tints for the menu bar.
    static func bollard() -> NSImage {
        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { _ in
            func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) {
                NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r).fill()
            }
            NSColor.black.setFill()
            box(2.5, 11.5, 11, 3.5, 1.75)  // cap
            box(5.5, 8.75, 5, 4, 0)        // neck, with the rope between two gaps
            box(4, 5.5, 8, 2.25, 1.1)
            box(5.5, 3, 5, 1.5, 0)
            box(1.5, 1, 13, 2.5, 1.25)     // base
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Mooring"
        return image
    }
}
