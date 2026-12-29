// Drags an icon out of a running Undernotch's view onto the menu bar, and says what is hidden before and after:
// build/demo 60 & build/…/Undernotch -hide YES -keep 4 -button shelf|notch & then:
// mkdir -p build/o && cp tools/out-test.swift build/o/main.swift && swiftc -o build/out tools/bar.swift build/o/main.swift && build/out [which icon]
import AppKit
let src = CGEventSource(stateID: .hidSystemState), home = CGEvent(source: nil)!.location
func view() -> CGRect? {
    (CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as! [[String: Any]]).first { $0["kCGWindowOwnerName"] as? String == "Undernotch" && $0["kCGWindowLayer"] as? Int == 101 }
        .map { CGRect(dictionaryRepresentation: $0["kCGWindowBounds"] as! NSDictionary)! }
}
func post(_ t: CGEventType, _ p: CGPoint) { let e = CGEvent(mouseEventSource: src, mouseType: t, mouseCursorPosition: p, mouseButton: .left)!; e.flags = []; e.post(tap: .cghidEventTap); usleep(16_000) }
func shown() -> [String] { let m = more; return bar().sorted { $0.x < $1.x }.filter { !isStacked($0, m) && $0.x > 960 && $0.name != "sys" && !$0.id.hasPrefix("live") }.map(\.name) }
func open() -> CGRect? { let b = CGPoint(x: undernotchButton().mid, y: 16); post(.mouseMoved, b); post(.leftMouseDown, b); post(.leftMouseUp, b); usleep(1_200_000); return view() }
func drag(_ a: CGPoint, _ b: CGPoint, shot: Bool = false) {
    post(.mouseMoved, a); usleep(60_000); post(.leftMouseDown, a); usleep(60_000)
    for i in 1...20 { post(.leftMouseDragged, CGPoint(x: a.x + (b.x - a.x) * CGFloat(i) / 20, y: a.y + (b.y - a.y) * CGFloat(i) / 20)) }
    if shot { let p = Process(); p.launchPath = "/usr/sbin/screencapture"; p.arguments = ["-x", "-R700,0,1028,200", "build/out.png"]; p.launch(); p.waitUntilExit() }
    post(.leftMouseUp, b)
}
setlinebuf(stdout)
let n = Int(CommandLine.arguments.dropFirst().first ?? "") ?? 0
let before = undernotchButton().name
print("shown:", shown(), before)
guard let v = open() else { print("no view"); exit(1) }
let notch = v.minY < 5, a = CGPoint(x: v.minX + (notch ? 60 + 116 * CGFloat(n) : 24 + 44 * CGFloat(n)), y: notch ? 74 : v.minY + 20)
drag(a, CGPoint(x: a.x, y: v.maxY + 80)); usleep(400_000)
print("dropped on the desktop: view", view() == nil ? "closed" : "open", shown())
drag(a, CGPoint(x: 1300, y: 14), shot: true)
let t = Date(), was = bar().first { $0.name.hasPrefix("Undernotch:Undernotch,") }?.name ?? before
while (bar().first { $0.name.hasPrefix("Undernotch:Undernotch,") }?.name ?? was) == was, Date().timeIntervalSince(t) < 9 { usleep(50_000); if CommandLine.arguments.count > 2 { print(String(format: "%.2f", Date().timeIntervalSince(t)), line()) } }
print(String(format: "dropped on the bar, %.1f s:", Date().timeIntervalSince(t)), bar().first { $0.name.hasPrefix("Undernotch:Undernotch,") }?.name ?? "?"); usleep(2_000_000)
print("shown:", shown(), "«", more?.id ?? "none", CGEventSource.flagsState(.hidSystemState).contains(.maskCommand) ? "⌘ STUCK" : "")
post(.mouseMoved, home)
