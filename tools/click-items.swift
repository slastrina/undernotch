// Sample icons that say how they were clicked, left or right, and open a popover or a menu like real apps do:
// swiftc -o build/clicks tools/click-items.swift && build/clicks [seconds] [kind…]
import AppKit
#if COVER
/// Tauri lays a view like this over the button. It sees only real clicks, never an Accessibility press.
@objc(TaoTrayTarget) final class Cover: NSView {
    var hit: (String) -> Void = { _ in }
    override func mouseDown(with e: NSEvent) {}
    override func mouseUp(with e: NSEvent) { hit("left") }
    override func rightMouseDown(with e: NSEvent) {}
    override func rightMouseUp(with e: NSEvent) { hit("RIGHT") }
}
#endif
let kinds = CommandLine.arguments.count > 2 ? Array(CommandLine.arguments.dropFirst(2)) : ["Panel", "Menu"]   // with -D COVER every icon is one like Tauri's
final class D: NSObject, NSApplicationDelegate {
    var items: [NSStatusItem] = []; let pop = NSPopover()
    func applicationDidFinishLaunching(_ n: Notification) {
        for name in kinds {
            let s = NSStatusBar.system.statusItem(withLength: 30); s.button!.title = name.prefix(1) + "!"; s.button!.setAccessibilityLabel(name)
            s.button!.target = self; s.button!.action = #selector(hit); s.button!.identifier = .init(name); s.button!.sendAction(on: [.leftMouseUp, .rightMouseUp]); items.append(s)
            #if COVER
            do {
                s.button!.action = nil; let v = Cover(frame: s.button!.bounds); v.autoresizingMask = [.width, .height]; s.button!.addSubview(v)
                v.hit = { [weak self] how in self?.say(name, how, s.button!); self?.show(s.button!) }
            }
            #endif
        }
        pop.contentViewController = NSViewController(); pop.contentViewController!.view = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 90)); pop.behavior = .transient
        DispatchQueue.main.asyncAfter(deadline: .now() + (Double(CommandLine.arguments.dropFirst().first ?? "") ?? 30)) { exit(0) }
    }
    func say(_ n: String, _ how: String, _ b: NSView) { print(String(format: "%.3f", Date().timeIntervalSince1970), n, how, "at x", Int(b.window!.frame.minX)); fflush(stdout) }
    func show(_ b: NSView) { pop.show(relativeTo: b.bounds, of: b, preferredEdge: .minY); DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.pop.close() } }
    @objc func hit(_ b: NSStatusBarButton) {
        let e = NSApp.currentEvent, right = e?.type == .rightMouseUp
        say(b.identifier!.rawValue, right ? "RIGHT" : e?.modifierFlags.contains(.control) == true ? "control-left" : "left", b)
        if b.identifier!.rawValue == "Toggle" { return }
        if right || b.identifier!.rawValue == "Menu" {
            let m = NSMenu(); m.addItem(withTitle: right ? "Right menu" : "Left menu", action: nil, keyEquivalent: ""); let i = items.first { $0.button === b }!
            let t = Timer(timeInterval: 1, repeats: false) { _ in m.cancelTracking() }; RunLoop.main.add(t, forMode: .common)
            i.menu = m; b.performClick(nil); i.menu = nil
        } else { show(b) }
    }
}
let a = NSApplication.shared, d = D(); a.setActivationPolicy(.accessory); a.delegate = d; a.run()
