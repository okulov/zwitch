import AppKit

// Фон окна DMG. ВАЖНО: dmgbuild кладёт фон 1:1 пиксель→пойнт → размер строго 600×400 px
// (без retina-удвоения, иначе обрежется). Рендерим через NSBitmapImageRep.
//
// СВЕТЛЫЙ фон намеренно: цвет подписей иконок (Zwitch.app / Applications) задаёт Finder
// по системной теме — в светлой это ЧЁРНЫЙ, и он нечитаем на тёмном фоне. Белым их сделать
// программно нельзя. Светлый фон = подписи читаются (стандарт для DMG).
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

// светлый фон + мягкий вертикальный градиент
NSGradient(starting: NSColor(srgbRed: 0.96, green: 0.975, blue: 0.99, alpha: 1),
           ending:   NSColor(srgbRed: 0.90, green: 0.93, blue: 0.96, alpha: 1))?
    .draw(in: NSRect(x: 0, y: 0, width: Wf, height: Hf), angle: -90)
// тонкое тиловое свечение сверху
if let g = NSGradient(colors: [
    NSColor(srgbRed: 0.0, green: 0.85, blue: 0.65, alpha: 0.12),
    NSColor.clear]) {
    g.draw(fromCenter: NSPoint(x: Wf*0.5, y: Hf*0.98), radius: 0,
           toCenter: NSPoint(x: Wf*0.5, y: Hf*0.98), radius: 360, options: [])
}

let ink   = NSColor(srgbRed: 0.05, green: 0.07, blue: 0.10, alpha: 1)
let muted  = NSColor(srgbRed: 0.40, green: 0.46, blue: 0.53, alpha: 1)
let teal  = NSColor(srgbRed: 0.0, green: 0.66, blue: 0.50, alpha: 1)   // глубже для контраста на светлом

// CoreGraphics y снизу вверх. Иконки на 190 pt от ВЕРХА → 210 от низа.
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

// стрелка между слотами (app x=150 → Applications x=450)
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
// путь относительно скрипта (app/scripts → app/Resources), без личных путей
let out = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().appendingPathComponent("Resources/dmg-bg.png").path
if let png = rep.representation(using: .png, properties: [:]) {
    try? png.write(to: URL(fileURLWithPath: out)); print("dmg-bg.png →", out, "(\(W)×\(H))")
} else { print("encode failed") }
