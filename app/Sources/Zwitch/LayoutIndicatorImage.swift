import AppKit
import ZwitchCore

extension NSImage {
    /// MenuBarExtra extracts the image and drops SwiftUI's opacity modifier.
    /// Bake the alpha into the template so AppKit still picks the tint for the background.
    func menuBarTemplate(opacity: Double) -> NSImage {
        guard opacity < 1 else { return self }
        let image = NSImage(size: size, flipped: false) { rect in
            self.draw(in: rect, from: .zero, operation: .sourceOver, fraction: opacity)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = accessibilityDescription
        return image
    }
}

extension LayoutIndicator {
    /// A template lets the menu bar tint both styles, including when the menu is selected.
    func image(badge: MenuBarIcon.Badge?, inMenu: Bool = false) -> NSImage {
        let size = NSSize(width: badge == nil ? 22 : 29, height: 16)
        let filled = inMenu || self.filled
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.set()
            let rect = NSRect(x: 0, y: 0, width: 22, height: 16)
            if filled {
                NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5).fill()
            } else {
                NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 4.5, yRadius: 4.5).stroke()
            }

            // Cut the letters out of a solid key. Keep the same width across switches.
            NSGraphicsContext.saveGraphicsState()
            if filled { NSGraphicsContext.current?.cgContext.setBlendMode(.destinationOut) }
            let font = NSFont.systemFont(ofSize: text.count == 1 ? 12 : 11, weight: .bold)
            let label = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.black])
            let width = label.size().width
            let scale = min(1, 17 / max(width, 1))
            NSGraphicsContext.current?.cgContext.scaleBy(x: scale, y: 1)
            label.draw(at: NSPoint(x: rect.midX / scale - width / 2, y: (rect.height - label.size().height) / 2))
            NSGraphicsContext.restoreGraphicsState()

            switch badge {
            case .warning:
                ("!" as NSString).draw(at: NSPoint(x: 24, y: 0), withAttributes: [
                    .font: NSFont.systemFont(ofSize: 13, weight: .heavy), .foregroundColor: NSColor.black
                ])
            case .update:
                NSBezierPath(ovalIn: NSRect(x: 24, y: 6, width: 4, height: 4)).fill()
            case nil: break
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Zwitch, \(name)"
        return image
    }
}
