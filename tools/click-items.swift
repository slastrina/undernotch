// Sample icons that say how they were clicked, left or right, and open a popover or a menu like real apps do:
// swiftc -o build/clicks tools/click-items.swift && build/clicks [seconds]
import AppKit
final class D: NSObject, NSApplicationDelegate {
    var items: [NSStatusItem] = []; let pop = NSPopover()
    func applicationDidFinishLaunching(_ n: Notification) {
        for name in ["Panel", "Menu"] {
            let s = NSStatusBar.system.statusItem(withLength: 30); s.button!.title = name.prefix(1) + "!"; s.button!.setAccessibilityLabel(name)
            s.button!.target = self; s.button!.action = #selector(hit); s.button!.identifier = .init(name); s.button!.sendAction(on: [.leftMouseUp, .rightMouseUp]); items.append(s)
        }
        pop.contentViewController = NSViewController(); pop.contentViewController!.view = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 90)); pop.behavior = .transient
        DispatchQueue.main.asyncAfter(deadline: .now() + (Double(CommandLine.arguments.dropFirst().first ?? "") ?? 30)) { exit(0) }
    }
    @objc func hit(_ b: NSStatusBarButton) {
        let e = NSApp.currentEvent, right = e?.type == .rightMouseUp
        print(String(format: "%.3f", Date().timeIntervalSince1970), b.identifier!.rawValue, right ? "RIGHT" : e?.modifierFlags.contains(.control) == true ? "control-left" : "left", "at x", Int(b.window!.frame.minX)); fflush(stdout)
        if right || b.identifier!.rawValue == "Menu" {
            let m = NSMenu(); m.addItem(withTitle: right ? "Right menu" : "Left menu", action: nil, keyEquivalent: ""); let i = items.first { $0.button === b }!
            let t = Timer(timeInterval: 1, repeats: false) { _ in m.cancelTracking() }; RunLoop.main.add(t, forMode: .common)
            i.menu = m; b.performClick(nil); i.menu = nil
        } else { pop.show(relativeTo: b.bounds, of: b, preferredEdge: .minY); DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.pop.close() } }
    }
}
let a = NSApplication.shared, d = D(); a.setActivationPolicy(.accessory); a.delegate = d; a.run()
