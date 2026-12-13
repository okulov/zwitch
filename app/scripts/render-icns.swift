import AppKit

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
let iconset = "\(outDir)/Zwitch.iconset"
try? FileManager.default.createDirectory(atPath: iconset, withIntermediateDirectories: true)

func drawZmono(_ px: CGFloat) -> Data? {
    let img = NSImage(size: NSSize(width: px, height: px))
    img.lockFocus()
    NSGraphicsContext.current?.imageInterpolation = .high
    let rect = NSRect(x: 0, y: 0, width: px, height: px)
    let r = rect.insetBy(dx: px * 0.07, dy: px * 0.07)   // slight margins for the macOS grid
    let path = NSBezierPath(roundedRect: r, xRadius: r.width * 0.225, yRadius: r.height * 0.225)
    path.addClip()
    NSGradient(starting: NSColor(srgbRed: 0.0, green: 0.78, blue: 0.62, alpha: 1),
               ending: NSColor(srgbRed: 0.0, green: 0.50, blue: 0.78, alpha: 1))?
        .draw(in: r, angle: -90)
    let p = NSMutableParagraphStyle(); p.alignment = .center
    let font = NSFont.systemFont(ofSize: r.width * 0.66, weight: .black)
    let str = NSAttributedString(string: "Z", attributes: [.font: font, .foregroundColor: NSColor.white, .paragraphStyle: p])
    let sz = str.size()
    str.draw(at: NSPoint(x: r.midX - sz.width/2, y: r.midY - sz.height/2))
    img.unlockFocus()
    guard let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
    rep.size = NSSize(width: px, height: px)
    return rep.representation(using: .png, properties: [:])
}

let specs: [(String, CGFloat)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]
for (name, px) in specs {
    if let data = drawZmono(px) {
        try? data.write(to: URL(fileURLWithPath: "\(iconset)/\(name).png"))
        print("\(name) \(Int(px))px")
    }
}
print("iconset → \(iconset)")
