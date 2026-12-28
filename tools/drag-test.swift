// ⌘-drags its own sample icons with real events, with Undernotch running and hiding on:
// swiftc -o build/drag tools/drag-test.swift && build/drag
import AppKit
let src = CGEventSource(stateID: .hidSystemState)
func post(_ t: CGEventType, _ x: CGFloat, _ f: CGEventFlags = .maskCommand) {
    let e = CGEvent(mouseEventSource: src, mouseType: t, mouseCursorPosition: CGPoint(x: x, y: 16), mouseButton: .left)!
    e.flags = f; e.post(tap: .cghidEventTap)
}
func nap(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
func bar() -> [(x: CGFloat, w: CGFloat, name: String, on: Bool)] {
    (CGWindowListCopyWindowInfo(.optionAll, 0) as! [[String: Any]]).filter { $0["kCGWindowLayer"] as? Int == 25 }.compactMap {
        let b = $0["kCGWindowBounds"] as! [String: CGFloat]
        return b["Height"]! < 60 && b["Y"]! < 6 ? (b["X"]!, b["Width"]!, $0["kCGWindowName"] as? String ?? "", $0["kCGWindowIsOnscreen"] as? Bool ?? false) : nil
    }
}
final class D: NSObject, NSApplicationDelegate {
    var items: [String: NSStatusItem] = [:]
    func applicationDidFinishLaunching(_ n: Notification) {
        for (i, name) in ["A", "B"].enumerated() {
            UserDefaults.standard.set(90.0 + Double(i), forKey: "NSStatusItem Preferred Position Drag\(name)")
            let s = NSStatusBar.system.statusItem(withLength: 24); s.autosaveName = "Drag\(name)"; s.button!.title = name; s.length = 26; items[name] = s
        }
        Task { @MainActor in
            await nap(1500); report("start")
            await drag("A", to: undernotch()); await nap(CommandLine.arguments.count > 1 ? 7500 : 3500); report("A dropped on the button")
            await drag("B", to: 640); await nap(1200); report("B dragged past the notch")
            exit(0)
        }
    }
    func undernotch() -> CGFloat { let u = bar().filter { $0.name == "Undernotch" && $0.on }.max { $0.x < $1.x }!; return u.x + u.w / 2 }
    @MainActor func drag(_ name: String, to: CGFloat) async {
        let home = CGEvent(source: nil)!.location, from = items[name]!.button!.window!.frame.midX
        post(.mouseMoved, from); await nap(60); post(.leftMouseDown, from); await nap(80)
        for i in 1...15 { post(.leftMouseDragged, from + (to - from) * CGFloat(i) / 15); await nap(16) }
        await nap(250); post(.leftMouseUp, to); await nap(20)
        // Without this macOS goes on believing ⌘ is held, and every later click is a ⌘-click.
        let end = CGEvent(mouseEventSource: src, mouseType: .mouseMoved, mouseCursorPosition: home, mouseButton: .left)!
        end.flags = []; end.post(tap: .cghidEventTap)
    }
    @MainActor func report(_ t: String) {
        let d = bar().first { $0.name.hasPrefix("Divider") }
        let where_ = items.keys.sorted().map { n in let f = items[n]!.button!.window!.frame; return "\(n) at \(Int(f.minX)) \(d.map { f.midX < $0.x + $0.w / 2 ? "hidden" : "shown" } ?? "no divider")" }
        print(t + ":", where_.joined(separator: ", "), "| divider", d.map { "\(Int($0.x))+\(Int($0.w))" } ?? "-", "button", Int(undernotch()), CGEventSource.flagsState(.hidSystemState).contains(.maskCommand) ? "⌘ STUCK" : ""); fflush(stdout)
    }
}
let a = NSApplication.shared, d = D(); a.setActivationPolicy(.accessory); a.delegate = d; a.run()
