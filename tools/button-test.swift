// Clicks a running Undernotch's button with real events and says whether its view stays open and closes:
// swiftc -o build/button tools/button-test.swift && build/button
import AppKit
let src = CGEventSource(stateID: .hidSystemState), home = CGEvent(source: nil)!.location
func windows() -> [[String: Any]] { CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as! [[String: Any]] }
func rect(_ w: [String: Any]) -> CGRect { CGRect(dictionaryRepresentation: w["kCGWindowBounds"] as! NSDictionary)! }
func view() -> String { windows().first { $0["kCGWindowOwnerName"] as? String == "Undernotch" && $0["kCGWindowLayer"] as? Int == 101 }.map { let r = rect($0); return "open, \(Int(r.width))x\(Int(r.height)), middle \(Int(r.midX))" } ?? "closed" }
func click(_ p: CGPoint) { for t in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] { CGEvent(mouseEventSource: src, mouseType: t, mouseCursorPosition: p, mouseButton: .left)!.post(tap: .cghidEventTap); usleep(60_000) } }
let b = windows().filter { $0["kCGWindowName"] as? String == "Undernotch" && $0["kCGWindowLayer"] as? Int == 25 }.map(rect).max { $0.minX < $1.minX }!
let at = CGPoint(x: b.midX, y: 16)
print("button middle", Int(b.midX))
click(at); usleep(1_200_000); print("clicked:", view())
usleep(3_000_000); print("3 s later, pointer still on the button:", view())
if CommandLine.arguments.count > 1 { let p = Process(); p.launchPath = "/usr/sbin/screencapture"; p.arguments = ["-x", CommandLine.arguments[1]]; p.launch(); p.waitUntilExit() }
click(at); usleep(1_200_000); print("clicked again:", view())
click(at); usleep(1_200_000); print("and again:", view())
click(CGPoint(x: 640, y: 16)); usleep(700_000); print("clicked elsewhere:", view())
CGEvent(mouseEventSource: src, mouseType: .mouseMoved, mouseCursorPosition: home, mouseButton: .left)!.post(tap: .cghidEventTap)
