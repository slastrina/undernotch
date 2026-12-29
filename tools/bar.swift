// The menu bar as MenuBarAgent lists it, for the other tools: swiftc -o build/<tool> tools/bar.swift tools/<tool>.swift
import AppKit
func ax(_ e: AXUIElement, _ k: String) -> CFTypeRef? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v : nil }
func axFrame(_ e: AXUIElement) -> CGRect { var r = CGRect.zero; if let v = ax(e, "AXFrame") { AXValueGetValue(v as! AXValue, .cgRect, &r) }; return r }
struct Entry { var x: CGFloat, end: CGFloat, name: String, id: String; var mid: CGFloat { (x + end) / 2 } }
let agent = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.MenuBarAgent")[0].processIdentifier
func bar() -> [Entry] {
    let g = AXUIElementCreateApplication(agent)
    return ((ax(g, "AXWindows") as? [AXUIElement])?.first.flatMap { ax($0, "AXChildren") as? [AXUIElement] } ?? []).map { x in
        var pid: pid_t = 0; let k = (ax(x, "AXChildren") as? [AXUIElement])?.first; if let k { AXUIElementGetPid(k, &pid) }
        let own = pid == getpid(), said = own ? "" : k.map { (ax($0, "AXDescription") as? String ?? "") + (ax($0, "AXTitle") as? String ?? "") } ?? ""
        let f = axFrame(x)
        return Entry(x: f.minX, end: f.maxX, name: pid == agent || pid == 0 ? "sys" : (own ? "own" : NSRunningApplication(processIdentifier: pid)?.localizedName ?? "?") + (said.isEmpty ? "" : ":" + said), id: ax(x, "AXIdentifier") as? String ?? "")
    }
}
var more: Entry? { bar().first { $0.id.hasPrefix("menu-bar-overflow-indicator") } }
/// An item behind the « ends where the « ends.
func isStacked(_ e: Entry, _ m: Entry?) -> Bool { m.map { !$0.id.hasSuffix("expanded") && abs(e.end - $0.end) <= 4 } ?? false }
/// Our button: the Undernotch item that says how many are hidden.
func undernotchButton() -> Entry { bar().first { $0.name.hasPrefix("Undernotch:Undernotch,") }! }
func line() -> String { let m = more; return bar().sorted { $0.x < $1.x }.map { "\(Int($0.x))-\(Int($0.end))\(isStacked($0, m) ? "~" : "") \($0.id.isEmpty ? $0.name : $0.id)" }.joined(separator: " | ") }
