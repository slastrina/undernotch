// Sets the views in pictures/views (real window captures, see SPEC.md) on a drawn desktop:
// swift tools/pictures.swift  ->  pictures/shots/*.jpg at 2880×1800
// swift tools/pictures.swift clip  ->  build/clip.mp4 and build/drag.mp4, the animations on iokig.com (needs ffmpeg)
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
func canvas() -> NSBitmapImageRep {
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W), pixelsHigh: Int(H), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r); NSGraphicsContext.current!.imageInterpolation = .high
    return r
}
func desktop(_ ground: [UInt32], button: Bool = true) {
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
    if button { symbol("chevron.down.square", W - 900, mid, 46); text("6", W - 860, mid - 29, 47, .medium) }
    for (i, t) in ["Finder", "File", "Edit"].enumerated() { text(t, [60, 270, 400][i], mid - 29, 47, i == 0 ? .bold : .medium) }
    c(0x000000).setFill(); NSBezierPath(roundedRect: box(notch.x, -60, notch.w, bar + 60), xRadius: 36, yRadius: 36).fill()
}
func shot(_ file: String, _ title: String, _ line: String, _ ground: [UInt32], button: Bool = true, _ draw: () -> Void) {
    let r = canvas(); desktop(ground, button: button); draw()
    text(title, 150, 1310, 128, .bold); text(line, 156, 1490, 60, .medium, c(0xFFFFFF, 0.94))
    try! r.representation(using: .jpeg, properties: [.compressionFactor: 0.93])!.write(to: URL(fileURLWithPath: "pictures/shots/\(file).jpg"))
}
func view(_ n: String, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat) {
    let i = NSImage(contentsOfFile: "pictures/views/\(n).png")!.representations[0]
    NSGraphicsContext.saveGraphicsState(); let sh = NSShadow(); sh.shadowColor = c(0, 0.4); sh.shadowBlurRadius = 60; sh.shadowOffset = NSSize(width: 0, height: -18); if n != "strip" { sh.set() }
    i.draw(in: box(x, y, CGFloat(i.pixelsWide) * s, CGFloat(i.pixelsHigh) * s), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    NSGraphicsContext.restoreGraphicsState()
}
let warm: [UInt32] = [0xD9583B, 0xF6B08A, 0x8F2F3C, 0x4A1C33], sea: [UInt32] = [0x176B87, 0x86C8BC, 0x0F4C64, 0x0B2F44]
let plum: [UInt32] = [0x6B2D5C, 0xF0A07C, 0x4A1C48, 0x2B1130], ink: [UInt32] = [0x2C3E7A, 0xF2B880, 0x1E2B5C, 0x131B3D], brick: [UInt32] = [0xB23A48, 0xF7B48E, 0x7A2233, 0x43142A]
let mid = notch.x + notch.w / 2
// The shelf hangs under its button. In it and in the notch panel, places are in the captured view's own pixels.
let shelfAt = CGPoint(x: W - 860 - 572 * k / 2, y: bar + 24)
func inShelf(_ x: CGFloat) -> CGPoint { CGPoint(x: shelfAt.x + x * k, y: shelfAt.y + 40 * k) }
let panelAt = mid - 736 * k / 2, panelTall: CGFloat = 396 * k

// MARK: the clip

/// An app's own menu, as on its page on iokig.com, beside the notch, where macOS opens a hidden item's menu.
let menuScale: CGFloat = 1.45, menuAt = CGPoint(x: notch.x + notch.w - 20, y: bar - 32)
func menu(_ n: String) {
    let i = NSImage(contentsOfFile: "pictures/menus/\(n).webp")!.representations[0]
    NSGraphicsContext.saveGraphicsState()
    if n == "slotload" {   // its shadow is cut off at the picture's edge, so it gets a new one
        let o = inMenu(30, 30), body = NSBezierPath(roundedRect: box(o.x, o.y, 597 * menuScale, 1220 * menuScale), xRadius: 16 * menuScale, yRadius: 16 * menuScale)
        NSGraphicsContext.saveGraphicsState(); let sh = NSShadow(); sh.shadowColor = c(0, 0.4); sh.shadowBlurRadius = 60; sh.shadowOffset = NSSize(width: 0, height: -18); sh.set()
        c(0x2A2B33).setFill(); body.fill(); NSGraphicsContext.restoreGraphicsState(); body.addClip()
    }
    i.draw(in: box(menuAt.x, menuAt.y, CGFloat(i.pixelsWide) * menuScale, CGFloat(i.pixelsHigh) * menuScale), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    NSGraphicsContext.restoreGraphicsState()
}
func inMenu(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: menuAt.x + x * menuScale, y: menuAt.y + y * menuScale) }
/// Tokenrunway's item as it is in the bar, with the red icon for a limit that runs out.
func runway(_ x: CGFloat, _ y: CGFloat) {
    NSImage(contentsOfFile: "pictures/icons/tokenrunway.png")!.draw(in: box(x - 88, y - 34, 68, 68))
    text("78%", x - 14, y - 29, 47, .medium)
}
/// 0…1 while something appears, stays and goes.
func shown(_ t: Double, _ from: Double, _ to: Double) -> CGFloat { max(0, min(1, min((t - from) / 0.16, (to - t) / 0.12))) }
func fade(_ a: CGFloat, _ d: () -> Void) {
    guard a > 0 else { return }
    let g = NSGraphicsContext.current!.cgContext
    g.saveGState(); g.setAlpha(a); g.beginTransparencyLayer(auxiliaryInfo: nil); d(); g.endTransparencyLayer(); g.restoreGState()
}
/// Draws each moment, puts the pointer on top and makes the film. `path` is where the pointer is, by time; it eases
/// from one stop to the next. `presses` are when its button is down.
func film(_ file: String, length: Double, tall: Int, path: [(Double, CGPoint)], presses: [ClosedRange<Double>], _ draw: (Double, CGPoint) -> Void) throws {
    let fps = 30.0
    func pointer(_ t: Double) -> CGPoint {
        let i = path.lastIndex { $0.0 <= t }!; guard i + 1 < path.count else { return path[i].1 }
        let (a, p) = path[i], (b, q) = path[i + 1], u = (t - a) / (b - a), e = u * u * (3 - 2 * u)
        return CGPoint(x: p.x + (q.x - p.x) * e, y: p.y + (q.y - p.y) * e)
    }
    let f = Process(), pipe = Pipe(); f.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    f.arguments = ["ffmpeg", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgba", "-s", "\(Int(W))x\(Int(H))", "-r", "\(Int(fps))", "-i", "-", "-vf", "crop=\(Int(W)):\(tall):0:0,scale=1920:\(tall * 2 / 3 / 2 * 2):flags=lanczos",
                   "-c:v", "libx264", "-crf", "20", "-preset", "slow", "-pix_fmt", "yuv420p", "-color_primaries", "bt709", "-color_trc", "bt709", "-colorspace", "bt709", "-movflags", "+faststart", "-an", "build/\(file).mp4"]
    f.standardInput = pipe; try f.run()
    for n in 0..<Int(length * fps) { autoreleasepool {
        let t = Double(n) / fps, r = canvas(), p = pointer(t)
        draw(t, p)
        let s = presses.contains { $0.contains(t) } ? 4.6 * 0.86 : 4.6, arrow = NSBezierPath()
        for (i, q) in [(0.0, 0.0), (0, 17), (4, 13.2), (6.6, 19.2), (9.2, 18.1), (6.6, 12.2), (12.2, 12.2)].enumerated() {
            let to = NSPoint(x: p.x + q.0 * s, y: H - p.y - q.1 * s); i == 0 ? arrow.move(to: to) : arrow.line(to: to)
        }
        arrow.close(); arrow.lineJoinStyle = .round; arrow.lineWidth = 9; c(0xFFFFFF).setStroke(); arrow.stroke(); c(0x000000).setFill(); arrow.fill()
        NSGraphicsContext.current!.flushGraphics()
        pipe.fileHandleForWriting.write(Data(bytesNoCopy: r.bitmapData!, count: r.bytesPerRow * Int(H), deallocator: .none))
    } }
    try pipe.fileHandleForWriting.close(); f.waitUntilExit()
}
/// An icon goes from the shelf into the bar, and back behind the notch. It ends as it began, so it loops.
func dragClip() throws {
    let button = CGPoint(x: W - 872, y: bar / 2), away = CGPoint(x: 2060, y: 560), place = CGPoint(x: W - 1050, y: bar / 2), aside = CGPoint(x: W - 1170, y: 330)
    let icon = inShelf(61)
    let accent = c(0xF5734A), out = 2.5, landed = 3.7, back = 5.5, hidden = 6.7
    func carried(_ p: CGPoint, ring: Bool) {
        let tile = NSBezierPath(roundedRect: box(p.x - 112, p.y - 46, 224, 92), xRadius: 24, yRadius: 24)
        c(0x1C1A1C).setFill(); tile.fill(); tile.lineWidth = ring ? 7 : 3; (ring ? accent : c(0xFFFFFF, 0.3)).setStroke(); tile.stroke()
        runway(p.x, p.y)
    }
    try film("drag", length: 8, tall: 900, path: [(0, away), (0.3, away), (1, button), (1.4, button), (2.1, icon), (out, icon), (3.4, place), (3.8, place), (4.3, aside), (4.6, aside), (5.1, place), (back, place), (6.3, button), (6.9, button), (7.7, away), (8, away)],
             presses: [1.1...1.25, 2.3...landed, 5.3...hidden]) { t, p in
        desktop(warm, button: false)
        let inBar = t >= landed && t < hidden, over = t > 6.1 && t < hidden
        if over {
            let i = NSImage(systemSymbolName: "tray.and.arrow.down.fill", accessibilityDescription: nil)!.withSymbolConfiguration(.init(pointSize: 46, weight: .medium).applying(.init(paletteColors: [accent])))!
            i.draw(in: box(W - 900 - i.size.width / 2, bar / 2 - i.size.height / 2, i.size.width, i.size.height))
        } else { symbol("chevron.down.square", W - 900, bar / 2, 46) }
        text(inBar ? "5" : "6", W - 860, bar / 2 - 29, 47, .medium)
        if inBar, t < back { runway(place.x, place.y) }
        fade(shown(t, 1.15, landed + 0.12)) { view("shelf", shelfAt.x, shelfAt.y, k) }
        if t >= out, t < landed { carried(p, ring: p.y < bar) }
        if t >= back, t < hidden { carried(p, ring: over) }
        fade(shown(t, 4.8, hidden + 0.2)) {   // the key being held
            c(0xF4EFEC).setFill(); NSBezierPath(roundedRect: box(p.x + 74, p.y + 84, 104, 104), xRadius: 24, yRadius: 24).fill()
            text("⌘", p.x + 97, p.y + 98, 60, .semibold, c(0x2A2224))
        }
        fade(shown(t, 0.3, 4.4)) { text("Drag an icon out to keep it in the bar", 110, 700, 84, .bold) }
        fade(shown(t, 4.7, 7.8)) { text("Hold ⌘ and drop it on the button to hide it", 110, 700, 84, .bold) }
    }
}
func clip() throws {
    let button = CGPoint(x: W - 872, y: bar / 2), slotload = inShelf(431), eject = inMenu(535, 203), review = inMenu(278, 285), away = CGPoint(x: 2060, y: 800)
    let atNotch = CGPoint(x: mid, y: 70), pakyard = CGPoint(x: panelAt + 136 * k, y: 290 * k)
    let path: [(Double, CGPoint)] = [(0, away), (0.3, away), (1.1, button), (1.9, button), (2.6, slotload), (3.0, slotload), (3.7, eject), (4.5, eject), (5.2, atNotch), (5.9, atNotch), (6.5, pakyard), (6.9, pakyard), (7.6, review), (8.6, review), (9.2, away), (10, away)]
    try film("clip", length: 10, tall: 1221, path: path, presses: [1.3, 2.8, 4.4, 6.7, 8.5].map { $0...($0 + 0.14) }) { t, _ in
        desktop(warm)
        let g = NSGraphicsContext.current!.cgContext
        fade(shown(t, 1.33, 2.86)) { view("shelf", shelfAt.x, shelfAt.y, k) }
        fade(shown(t, 2.9, 4.55)) { menu("slotload") }
        let open = shown(t, 5.1, 6.76), ease = 1 - pow(1 - open, 3)
        if open > 0 {   // the notch grows into its panel
            let w = notch.w + (736 * k - notch.w) * ease, h = bar + (panelTall - bar) * ease
            g.saveGState(); NSBezierPath(roundedRect: box(mid - w / 2, -80, w, h + 80), xRadius: 50, yRadius: 50).addClip(); view("notch", panelAt, 0, k); g.restoreGState()
        }
        fade(shown(t, 6.8, 8.65)) { menu("pakyard") }
        fade(shown(t, 0.5, 4.6)) { text("Click the button", 110, 1040, 84, .bold) }
        fade(shown(t, 4.8, 9.2)) { text("Or point at the notch", 110, 1040, 84, .bold) }
    }
}
if CommandLine.arguments.contains("clip") { try clip(); try dragClip(); exit(0) }

shot("1-shelf", "Your hidden icons, back", "One click on the menu bar button, and there they are.", warm) { view("shelf", shelfAt.x, shelfAt.y, k) }
shot("2-notch", "Point at the notch", "It opens into a grid of your icons. Name any of them.", sea) { view("notch", panelAt, 0, k) }
shot("3-strip", "Scroll the menu bar", "Every icon you have, left and right.", plum, button: false) { view("strip", notch.x + notch.w - 1, 0, bar / 64) }
shot("4-finder", "Type a few letters", "Press Control-Option-Space, then Return to open the menu.", ink) { view("finder", 1000, 250, 1.3) }
shot("5-settings", "Use one way, or all four", "Give any icon a name, so you can find it.", brick) { view("settings", 1700, 210, 1.05) }
