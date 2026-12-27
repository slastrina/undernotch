// Draws the app icon at every size: swift tools/make-icon.swift Resources/Assets.xcassets/AppIcon.appiconset
import AppKit
let dir = CommandLine.arguments[1]
func c(_ h: UInt32) -> NSColor { NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1) }
func draw(_ px: Int) -> Data {
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
    let t = NSAffineTransform(); t.scale(by: CGFloat(px) / 1024); t.concat()
    let body = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    body.addClip()
    c(0xE8623F).setFill(); body.fill()
    c(0xF7B48E).setFill(); NSBezierPath(ovalIn: NSRect(x: 322, y: 150, width: 380, height: 380)).fill()
    c(0x8F2F3C).setFill()
    let hill = NSBezierPath(); hill.move(to: NSPoint(x: 100, y: 330)); hill.curve(to: NSPoint(x: 924, y: 290), controlPoint1: NSPoint(x: 360, y: 440), controlPoint2: NSPoint(x: 640, y: 160)); hill.line(to: NSPoint(x: 924, y: 100)); hill.line(to: NSPoint(x: 100, y: 100)); hill.fill()
    c(0x120D10).setFill()
    NSBezierPath(roundedRect: NSRect(x: 292, y: 744, width: 440, height: 300), xRadius: 64, yRadius: 64).fill()   // notch
    NSBezierPath(roundedRect: NSRect(x: 212, y: 500, width: 600, height: 176), xRadius: 62, yRadius: 62).fill()   // shelf
    for (i, h) in [0xFFFFFF, 0xF7B48E, 0xFFFFFF].enumerated() { c(UInt32(h)).setFill(); let x = CGFloat(284 + i * 172)
        (i == 1 ? NSBezierPath(ovalIn: NSRect(x: x, y: 532, width: 112, height: 112)) : NSBezierPath(roundedRect: NSRect(x: x, y: 532, width: 112, height: 112), xRadius: 30, yRadius: 30)).fill() }
    return r.representation(using: .png, properties: [:])!
}
var images: [[String: String]] = []
for s in [16, 32, 128, 256, 512] { for k in [1, 2] { let f = "icon_\(s)@\(k)x.png"; try! draw(s * k).write(to: URL(fileURLWithPath: "\(dir)/\(f)")); images.append(["idiom": "mac", "size": "\(s)x\(s)", "scale": "\(k)x", "filename": f]) } }
try! JSONSerialization.data(withJSONObject: ["images": images, "info": ["author": "xcode", "version": 1]], options: .prettyPrinted).write(to: URL(fileURLWithPath: "\(dir)/Contents.json"))
