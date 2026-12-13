import AppKit

// DMG window background. IMPORTANT: dmgbuild places the background 1:1 pixel→point, so the size is strictly 600×400 px
// (no retina doubling, otherwise it gets cropped). Rendered via NSBitmapImageRep.
//
// LIGHT background on purpose: the color of the icon labels (Zwitch.app / Applications) is set by Finder
// from the system theme - in light mode it is BLACK, and it is unreadable on a dark background. Making them white
// programmatically is not possible. Light background = labels are readable (the DMG standard).
let W = 600, H = 400
let Wf = CGFloat(W), Hf = CGFloat(H)

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: W, pixelsHigh: H,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0) else {
    print("rep failed"); exit(1)
}
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!
ctx.imageInterpolation = .high

// light background + soft vertical gradient
NSGradient(starting: NSColor(srgbRed: 0.96, green: 0.975, blue: 0.99, alpha: 1),
           ending:   NSColor(srgbRed: 0.90, green: 0.93, blue: 0.96, alpha: 1))?
    .draw(in: NSRect(x: 0, y: 0, width: Wf, height: Hf), angle: -90)
// subtle teal glow at the top
if let g = NSGradient(colors: [
    NSColor(srgbRed: 0.0, green: 0.85, blue: 0.65, alpha: 0.12),
    NSColor.clear]) {
    g.draw(fromCenter: NSPoint(x: Wf*0.5, y: Hf*0.98), radius: 0,
           toCenter: NSPoint(x: Wf*0.5, y: Hf*0.98), radius: 360, options: [])
}

let ink   = NSColor(srgbRed: 0.05, green: 0.07, blue: 0.10, alpha: 1)
let muted  = NSColor(srgbRed: 0.40, green: 0.46, blue: 0.53, alpha: 1)
let teal  = NSColor(srgbRed: 0.0, green: 0.66, blue: 0.50, alpha: 1)   // deeper for contrast on light

// CoreGraphics y goes bottom to top. Icons are 190 pt from the TOP → 210 from the bottom.
let iconY = Hf - 190

let ps = NSMutableParagraphStyle(); ps.alignment = .center
NSAttributedString(string: "Install Zwitch", attributes: [
    .font: NSFont.monospacedSystemFont(ofSize: 28, weight: .heavy),
    .foregroundColor: ink, .paragraphStyle: ps])
    .draw(in: NSRect(x: 0, y: Hf - 64, width: Wf, height: 36))
NSAttributedString(string: "drag the app into your Applications folder", attributes: [
    .font: NSFont.systemFont(ofSize: 14, weight: .regular),
    .foregroundColor: muted, .paragraphStyle: ps])
    .draw(in: NSRect(x: 0, y: Hf - 90, width: Wf, height: 22))

// arrow between the slots (app x=150 → Applications x=450)
teal.setStroke(); teal.setFill()
let shaft = NSBezierPath(); shaft.lineWidth = 6; shaft.lineCapStyle = .round
shaft.move(to: NSPoint(x: 232, y: iconY))
shaft.line(to: NSPoint(x: 360, y: iconY))
shaft.stroke()
let head = NSBezierPath()
head.move(to: NSPoint(x: 384, y: iconY))
head.line(to: NSPoint(x: 356, y: iconY + 15))
head.line(to: NSPoint(x: 356, y: iconY - 15))
head.close(); head.fill()
NSAttributedString(string: "drag", attributes: [
    .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .semibold),
    .foregroundColor: teal, .paragraphStyle: ps])
    .draw(in: NSRect(x: 232, y: iconY + 16, width: 152, height: 18))

NSAttributedString(string: "getzwitch.app", attributes: [
    .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .medium),
    .foregroundColor: NSColor(srgbRed: 0.55, green: 0.61, blue: 0.68, alpha: 1),
    .paragraphStyle: ps])
    .draw(in: NSRect(x: 0, y: 22, width: Wf, height: 18))

NSGraphicsContext.restoreGraphicsState()
// path relative to the script (app/scripts → app/Resources), without personal paths
let out = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().appendingPathComponent("Resources/dmg-bg.png").path
if let png = rep.representation(using: .png, properties: [:]) {
    try? png.write(to: URL(fileURLWithPath: out)); print("dmg-bg.png →", out, "(\(W)×\(H))")
} else { print("encode failed") }
