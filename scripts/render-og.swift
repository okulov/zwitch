import AppKit

let W = CGFloat(1200), H = CGFloat(630)
let img = NSImage(size: NSSize(width: W, height: H))
img.lockFocus()
let ctx = NSGraphicsContext.current!
ctx.imageInterpolation = .high

// background
NSColor(srgbRed: 0.039, green: 0.047, blue: 0.063, alpha: 1).setFill()
NSRect(x: 0, y: 0, width: W, height: H).fill()
// warm glow of the brand gradient
if let g = NSGradient(colors: [
    NSColor(srgbRed: 0.0, green: 0.85, blue: 0.65, alpha: 0.20),
    NSColor(srgbRed: 0.14, green: 0.58, blue: 1.0, alpha: 0.12),
    NSColor.clear]) {
    g.draw(fromCenter: NSPoint(x: W*0.78, y: H*0.92), radius: 0,
           toCenter: NSPoint(x: W*0.78, y: H*0.92), radius: 620, options: [])
}

// Z squircle on the left
let side = CGFloat(300)
let ix = CGFloat(96), iy = (H - side)/2
let r = NSRect(x: ix, y: iy, width: side, height: side)
let path = NSBezierPath(roundedRect: r, xRadius: side*0.225, yRadius: side*0.225)
NSGraphicsContext.saveGraphicsState(); path.addClip()
NSGradient(starting: NSColor(srgbRed: 0.0, green: 0.78, blue: 0.62, alpha: 1),
           ending: NSColor(srgbRed: 0.0, green: 0.50, blue: 0.78, alpha: 1))?.draw(in: r, angle: -90)
let zp = NSMutableParagraphStyle(); zp.alignment = .center
NSAttributedString(string: "Z", attributes: [.font: NSFont.systemFont(ofSize: side*0.66, weight: .black), .foregroundColor: NSColor.white, .paragraphStyle: zp])
    .draw(in: NSRect(x: r.minX, y: r.midY - side*0.40, width: side, height: side*0.8))
NSGraphicsContext.restoreGraphicsState()

// text on the right
let tx = ix + side + 64
let mono = NSFont.monospacedSystemFont(ofSize: 92, weight: .heavy)
NSAttributedString(string: "Zwitch", attributes: [.font: mono, .foregroundColor: NSColor.white])
    .draw(at: NSPoint(x: tx, y: H*0.54))
NSAttributedString(string: "Instant layout switching for Mac",
    attributes: [.font: NSFont.systemFont(ofSize: 34, weight: .regular),
                 .foregroundColor: NSColor(srgbRed: 0.55, green: 0.62, blue: 0.70, alpha: 1)])
    .draw(at: NSPoint(x: tx + 4, y: H*0.40))
NSAttributedString(string: "getzwitch.app",
    attributes: [.font: NSFont.monospacedSystemFont(ofSize: 26, weight: .medium),
                 .foregroundColor: NSColor(srgbRed: 0.0, green: 0.84, blue: 0.65, alpha: 1)])
    .draw(at: NSPoint(x: tx + 4, y: H*0.22))

img.unlockFocus()
// path relative to the script (scripts → site), without personal paths
let out = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().appendingPathComponent("site/og.png").path
if let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
   let png = rep.representation(using: .png, properties: [:]) {
    try? png.write(to: URL(fileURLWithPath: out)); print("og.png →", out)
}
