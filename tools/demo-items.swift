// Fills the menu bar with sample items, so the notch hides some: swift tools/demo-items.swift [seconds] [how many]
// The first six are the iokig apps that live in the menu bar, with the icons they ship (pictures/icons, run it from the
// repository's folder) and the titles that go with the menus in pictures/menus.
import AppKit
final class D: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var items: [NSStatusItem] = []
    let apps = ["Third Eye": "", "Slotload": "", "Rattleboard": "", "Pakyard": "151", "Tokenrunway": "78%", "Caffeinate": ""]
    let all = [("Third Eye", "third-eye"), ("Slotload", "slotload"), ("Rattleboard", "rattleboard"), ("Caffeinate", "cup.and.saucer"), ("Pakyard", "pakyard"), ("Tokenrunway", "tokenrunway"), ("Weather", "cloud.sun"), ("Clipboard", "doc.on.clipboard"), ("Backups", "externaldrive.badge.checkmark"), ("Microphone", "mic"), ("Passwords", "key"), ("Downloads", "arrow.down.circle"), ("Timer", "timer"), ("Notes", "note.text"), ("VPN", "lock.shield"), ("Messages", "bubble.left"), ("Calendar", "calendar"), ("Usage", "gauge.with.needle"), ("Coffee", "cup.and.saucer"), ("Display", "display")]
    func applicationDidFinishLaunching(_ n: Notification) {
        for (name, symbol) in all.prefix(CommandLine.arguments.count > 2 ? Int(CommandLine.arguments[2])! : 6) {
            let s = NSStatusBar.system.statusItem(withLength: apps[name].map { !$0.isEmpty } == true ? NSStatusItem.variableLength : NSStatusItem.squareLength)
            if let i = NSImage(contentsOfFile: "pictures/icons/\(symbol).png") {
                i.size = NSSize(width: 18, height: 18); i.isTemplate = name != "Tokenrunway"   // its red one, for a limit that runs out
                s.button?.image = i
            } else { s.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: name) }
            if let t = apps[name], !t.isEmpty { s.button?.title = t; s.button?.imagePosition = .imageLeading }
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
