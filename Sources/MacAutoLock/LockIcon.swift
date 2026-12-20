import AppKit

func menuBarIcon() -> NSImage {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
        NSColor.black.set()
        let shackle = NSBezierPath()
        shackle.move(to: NSPoint(x: 5, y: 10))
        shackle.appendArc(withCenter: NSPoint(x: 9, y: 12), radius: 4,
                          startAngle: 180, endAngle: 0, clockwise: true)
        shackle.line(to: NSPoint(x: 13, y: 10))
        shackle.lineWidth = 2
        shackle.stroke()

        let body = NSBezierPath(roundedRect: NSRect(x: 2, y: 1, width: 14, height: 10),
                                xRadius: 2, yRadius: 2)
        body.windingRule = .evenOdd
        // Cut out the A, keeping its triangular counter solid.
        body.move(to: NSPoint(x: 5, y: 2.5))
        for point in [(7, 2.5), (7.5, 4), (10.5, 4), (11, 2.5), (13, 2.5),
                      (10.2, 9.5), (7.8, 9.5)] {
            body.line(to: NSPoint(x: point.0, y: point.1))
        }
        body.close()
        body.move(to: NSPoint(x: 8, y: 5.5))
        body.line(to: NSPoint(x: 9, y: 8.3))
        body.line(to: NSPoint(x: 10, y: 5.5))
        body.close()
        body.fill()
        return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "Auto Lock"
    return image
}
