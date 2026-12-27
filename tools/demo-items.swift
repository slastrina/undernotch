// Fills the menu bar with sample items, so the notch hides some: swift tools/demo-items.swift [seconds]
import AppKit
final class D: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var items: [NSStatusItem] = []
    let all = [("Weather", "cloud.sun"), ("Clipboard", "doc.on.clipboard"), ("Backups", "externaldrive.badge.checkmark"), ("Microphone", "mic"), ("Passwords", "key"), ("Downloads", "arrow.down.circle"), ("Timer", "timer"), ("Notes", "note.text")]
    func applicationDidFinishLaunching(_ n: Notification) {
        for (name, symbol) in all {
            let s = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            s.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: name)
            s.button?.setAccessibilityLabel(name)
            let m = NSMenu(title: name); m.delegate = self
            for t in ["Open \(name)", "Settings…"] { m.addItem(withTitle: t, action: #selector(nothing), keyEquivalent: "").target = self }
            s.menu = m; items.append(s)
        }
        let life = CommandLine.arguments.count > 1 ? Double(CommandLine.arguments[1])! : 60
        DispatchQueue.main.asyncAfter(deadline: .now() + life) { exit(0) }
    }
    @objc func nothing() {}
    func menuWillOpen(_ m: NSMenu) {
        print("opened \(m.title)"); fflush(stdout)
        let t = Timer(timeInterval: 2.5, repeats: false) { _ in m.cancelTracking() }
        RunLoop.main.add(t, forMode: .common)
    }
}
let a = NSApplication.shared, d = D(); a.setActivationPolicy(.accessory); a.delegate = d; a.run()
