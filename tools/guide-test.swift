// Does what the welcome window asks for with its own sample icons and real events (it moves the pointer). Start a development build at
// the hiding step (defaults write <id> welcomeStep -int 2), installed copy quit, then:
// mkdir -p build/g && cp tools/guide-test.swift build/g/main.swift && swiftc -o build/guide tools/bar.swift build/g/main.swift && build/guide <pid>
import AppKit
let pid = pid_t(CommandLine.arguments[1])!, src = CGEventSource(stateID: .hidSystemState)
func nap(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
func all(_ e: AXUIElement) -> [AXUIElement] { [e] + ((ax(e, "AXChildren") as? [AXUIElement]) ?? []).flatMap(all) }
func guide() -> [AXUIElement] { ((ax(AXUIElementCreateApplication(pid), "AXWindows") as? [AXUIElement]) ?? []).filter { ax($0, "AXTitle") as? String == "Welcome to Undernotch" }.flatMap(all) }
func said() -> String { guide().compactMap { ax($0, "AXValue") as? String }.filter { ["Your turn", "Hidden.", "It's back", "Nothing is", "Hiding", "Bringing"].contains(where: $0.hasPrefix) }.joined(separator: " | ") }
func press(_ names: String...) -> Bool {
    guard let b = guide().first(where: { ax($0, "AXRole") as? String == "AXButton" && names.contains((ax($0, "AXTitle") as? String ?? "") + (ax($0, "AXDescription") as? String ?? "")) }) else { return false }
    return AXUIElementPerformAction(b, "AXPress" as CFString) == .success
}
func shelf() -> CGRect? {
    (CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as! [[String: Any]]).first { $0["kCGWindowOwnerPID"] as? Int == Int(pid) && $0["kCGWindowLayer"] as? Int == 101 }
        .map { CGRect(dictionaryRepresentation: $0["kCGWindowBounds"] as! NSDictionary)! }
}
func drag(_ a: CGPoint, _ b: CGPoint, _ f: CGEventFlags) async {
    let home = CGEvent(source: nil)!.location
    func post(_ t: CGEventType, _ p: CGPoint, _ f: CGEventFlags) { let e = CGEvent(mouseEventSource: src, mouseType: t, mouseCursorPosition: p, mouseButton: .left)!; e.flags = f; e.post(tap: .cghidEventTap) }
    post(.mouseMoved, a, f); await nap(60); post(.leftMouseDown, a, f); await nap(80)
    for i in 1...16 { post(.leftMouseDragged, CGPoint(x: a.x + (b.x - a.x) * CGFloat(i) / 16, y: a.y + (b.y - a.y) * CGFloat(i) / 16), f); await nap(16) }
    await nap(250); post(.leftMouseUp, b, f); await nap(20); post(.mouseMoved, home, [])
}
final class D: NSObject, NSApplicationDelegate {
    var item: NSStatusItem!
    @MainActor func place() -> String {
        let f = item.button!.window!.frame, l = bar().sorted { $0.x < $1.x }, e = l.filter { $0.name == "own" }.min { abs($0.x - f.minX) < abs($1.x - f.minX) }
        return e.map { isStacked($0, more) ? "hidden" : "shown at \(Int($0.x))" } ?? "not listed"
    }
    @MainActor func wait(_ start: String, _ seconds: Double = 15) async {
        let t = Date(); while !said().hasPrefix(start), Date().timeIntervalSince(t) < seconds { await nap(150) }
        print(String(format: "  %.1f s:", Date().timeIntervalSince(t)), said(), "| sample icon", place()); fflush(stdout)
    }
    func applicationDidFinishLaunching(_ n: Notification) {
        let name = "Guide\(getpid())"; UserDefaults.standard.set(90.0, forKey: "NSStatusItem Preferred Position \(name)")
        item = NSStatusBar.system.statusItem(withLength: 24); item.autosaveName = name; item.button!.title = "A"; item.length = 26
        Task { @MainActor in
            await nap(4500); print("hide:", said(), "| sample icon", place())
            await drag(CGPoint(x: item.button!.window!.frame.midX, y: 16), CGPoint(x: undernotchButton().mid, y: 16), .maskCommand)
            await wait("Hidden."); await nap(1500)
            print("continue:", press("Continue")); await nap(700); print("show:", said())
            print("Open Shelf:", press("Open Shelf")); await nap(1300)
            guard place() == "hidden", let v = shelf() else { print("no shelf, or the icon is not hidden"); exit(1) }
            // The one hidden last is the first in the shelf.
            await drag(CGPoint(x: v.minX + 24, y: v.minY + 20), CGPoint(x: undernotchButton().mid - 40, y: 14), [])
            await wait("It's back"); await nap(1200)
            print("⌘ held:", CGEventSource.flagsState(.hidSystemState).contains(.maskCommand)); exit(0)
        }
    }
}
let a = NSApplication.shared, d = D(); a.setActivationPolicy(.accessory); a.delegate = d; a.run()
