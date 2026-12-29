// ⌘-drags its own sample icons with real events, with Undernotch running and hiding on:
// swiftc -o build/drag tools/drag-test.swift && build/drag
import AppKit
let src = CGEventSource(stateID: .hidSystemState)
func post(_ t: CGEventType, _ x: CGFloat, _ f: CGEventFlags = .maskCommand) {
    let e = CGEvent(mouseEventSource: src, mouseType: t, mouseCursorPosition: CGPoint(x: x, y: 16), mouseButton: .left)!
    e.flags = f; e.post(tap: .cghidEventTap)
}
func nap(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
final class D: NSObject, NSApplicationDelegate {
    var items: [String: NSStatusItem] = [:]
    func applicationDidFinishLaunching(_ n: Notification) {
        for (i, name) in ["A", "B"].enumerated() {
            UserDefaults.standard.set(90.0 + Double(i), forKey: "NSStatusItem Preferred Position Drag\(getpid())\(name)")
            let s = NSStatusBar.system.statusItem(withLength: 24); s.autosaveName = "Drag\(getpid())\(name)"; s.button!.title = name; s.length = 26; items[name] = s
        }
        Task { @MainActor in
            await nap(4500); report("start")   // long enough for Undernotch to notice them
            await drag("A", to: undernotch()); await nap(CommandLine.arguments.count > 1 ? 7500 : 3500); report("A dropped on the button")
            await drag("B", to: 640); await nap(1200); report("B dragged past the notch")
            exit(0)
        }
    }
    func undernotch() -> CGFloat { undernotchButton().mid }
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
        let all = bar().sorted { $0.x < $1.x }, m = more
        let mine = items.keys.sorted().map { n in let x = items[n]!.button!.window!.frame; let e = all.filter { $0.name == "own" }.min { abs($0.x - x.minX) < abs($1.x - x.minX) }!; return "\(n) at \(Int(e.x)) \(isStacked(e, m) ? "hidden" : "shown")" }
        print(t + ":", mine.joined(separator: ", "), "| « at", m.map { Int($0.x) } ?? 0, "button", Int(undernotch()), CGEventSource.flagsState(.hidSystemState).contains(.maskCommand) ? "⌘ STUCK" : ""); fflush(stdout)
    }
}
let a = NSApplication.shared, d = D(); a.setActivationPolicy(.accessory); a.delegate = d; a.run()
