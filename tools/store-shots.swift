// Sets the views in store/views (real window captures, see SPEC.md) on a drawn desktop:
// swift tools/store-shots.swift  ->  store/screenshots/*.jpg at 2880×1800
import AppKit
func c(_ h: UInt32, _ a: CGFloat = 1) -> NSColor { NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a) }
let W: CGFloat = 2880, H: CGFloat = 1800
// y counts from the top in everything below
func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect { NSRect(x: x, y: H - y - h, width: w, height: h) }
func text(_ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor = .white, right: Bool = false) {
    let a = NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
    a.draw(at: NSPoint(x: right ? x - a.size().width : x, y: H - y - a.size().height))
}
func symbol(_ n: String, _ x: CGFloat, _ mid: CGFloat, _ size: CGFloat) {
    let i = NSImage(systemSymbolName: n, accessibilityDescription: nil)!.withSymbolConfiguration(.init(pointSize: size, weight: .medium).applying(.init(paletteColors: [.white])))!
    i.draw(in: box(x - i.size.width / 2, mid - i.size.height / 2, i.size.width, i.size.height))
}
let k: CGFloat = 1.9, bar: CGFloat = 64 * k          // the menu bar at 1.9 times a Retina screen's pixels
let notch = (x: CGFloat(760), w: 370 * k)
func shot(_ file: String, _ title: String, _ line: String, _ ground: [UInt32], button: Bool = true, _ draw: () -> Void) {
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W), pixelsHigh: Int(H), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r); NSGraphicsContext.current!.imageInterpolation = .high
    c(ground[0]).setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill()
    c(ground[1]).setFill(); NSBezierPath(ovalIn: box(1980, 760, 700, 700)).fill()
    for (i, y) in [CGFloat(1240), 1450].enumerated() {
        c(ground[2 + i]).setFill(); let p = NSBezierPath(), s: CGFloat = i == 0 ? 1 : -0.7
        p.move(to: NSPoint(x: 0, y: H - y)); p.curve(to: NSPoint(x: W, y: H - y - 40), controlPoint1: NSPoint(x: 900, y: H - y + 260 * s), controlPoint2: NSPoint(x: 1900, y: H - y - 260 * s)); p.line(to: NSPoint(x: W, y: 0)); p.line(to: .zero); p.fill()
    }
    c(0x000000, 0.42).setFill(); box(0, 0, W, bar).fill()
    let mid = bar / 2
    text("Sun 27 Dec  9:41", W - 50, mid - 29, 47, .medium, right: true)
    for (i, n) in ["switch.2", "wifi", "battery.75percent"].enumerated() { symbol(n, W - 520 - CGFloat(i) * 105, mid, 42) }
    if button { symbol("chevron.down.square", W - 900, mid, 46); text("8", W - 860, mid - 29, 47, .medium) }
    for (i, t) in ["Finder", "File", "Edit"].enumerated() { text(t, [60, 270, 400][i], mid - 29, 47, i == 0 ? .bold : .medium) }
    c(0x000000).setFill(); NSBezierPath(roundedRect: box(notch.x, -60, notch.w, bar + 60), xRadius: 36, yRadius: 36).fill()
    draw()
    text(title, 150, 1310, 128, .bold); text(line, 156, 1490, 60, .medium, c(0xFFFFFF, 0.94))
    try! r.representation(using: .jpeg, properties: [.compressionFactor: 0.93])!.write(to: URL(fileURLWithPath: "store/screenshots/\(file).jpg"))
}
func view(_ n: String, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat) {
    let i = NSImage(contentsOfFile: "store/views/\(n).png")!.representations[0]
    NSGraphicsContext.saveGraphicsState(); let sh = NSShadow(); sh.shadowColor = c(0, 0.4); sh.shadowBlurRadius = 60; sh.shadowOffset = NSSize(width: 0, height: -18); if n != "strip" { sh.set() }
    i.draw(in: box(x, y, CGFloat(i.pixelsWide) * s, CGFloat(i.pixelsHigh) * s), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    NSGraphicsContext.restoreGraphicsState()
}
let warm: [UInt32] = [0xD9583B, 0xF6B08A, 0x8F2F3C, 0x4A1C33], sea: [UInt32] = [0x176B87, 0x86C8BC, 0x0F4C64, 0x0B2F44]
let plum: [UInt32] = [0x6B2D5C, 0xF0A07C, 0x4A1C48, 0x2B1130], ink: [UInt32] = [0x2C3E7A, 0xF2B880, 0x1E2B5C, 0x131B3D], brick: [UInt32] = [0xB23A48, 0xF7B48E, 0x7A2233, 0x43142A]
let mid = notch.x + notch.w / 2
shot("1-shelf", "Your hidden icons, back", "The notch hides menu bar items. Undernotch shows them again.", warm) { view("shelf", mid - 720 * k / 2, bar + 24, k) }
shot("2-notch", "Point at the notch", "It opens into a grid of your icons. Name any of them.", sea) { view("notch", mid - 736 * k / 2, 0, k) }
shot("3-strip", "Scroll the menu bar", "Every icon you have, left and right.", plum, button: false) { view("strip", notch.x + notch.w - 1, 0, bar / 64) }
shot("4-finder", "Type a few letters", "Press Control-Option-Space, then Return to open the menu.", ink) { view("finder", 1000, 250, 1.3) }
shot("5-settings", "Use one way, or all four", "Give any icon a name, so you can find it.", brick) { view("settings", 1700, 210, 1.05) }
