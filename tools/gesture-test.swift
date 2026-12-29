// Drives a running Undernotch with real events and says which view opened:
// build/demo 60 & build/…/Undernotch & then: swift tools/gesture-test.swift
import AppKit
let src = CGEventSource(stateID: .hidSystemState)
func open() -> String {
    let l = CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as! [[String: Any]]
    let w = l.first { ($0["kCGWindowOwnerName"] as? String) == "Undernotch" && ($0["kCGWindowLayer"] as? Int) == 101 }
    guard let b = w?["kCGWindowBounds"] as? [String: CGFloat] else { return "none" }
    return "\(Int(b["Width"]!))x\(Int(b["Height"]!)) at \(Int(b["X"]!)),\(Int(b["Y"]!))"
}
func move(_ x: CGFloat, _ y: CGFloat) { CGEvent(mouseEventSource: src, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: x, y: y), mouseButton: .left)!.post(tap: .cghidEventTap) }
func key(_ k: CGKeyCode, _ f: CGEventFlags = []) { for d in [true, false] { let e = CGEvent(keyboardEventSource: src, virtualKey: k, keyDown: d)!; e.flags = f; e.post(tap: .cghidEventTap); usleep(30000) } }
func scroll(_ y: Int32) { CGEvent(scrollWheelEvent2Source: src, units: .line, wheelCount: 1, wheel1: y, wheel2: 0, wheel3: 0)!.post(tap: .cghidEventTap) }
let home = CGEvent(source: nil)!.location
let s = NSScreen.screens.first { $0.safeAreaInsets.top > 0 }!, x = (s.auxiliaryTopLeftArea!.maxX + s.auxiliaryTopRightArea!.minX) / 2
move(400, 600); usleep(300_000); print("start:", open())
move(x, 14); usleep(1_600_000); print("hover notch:", open())
move(400, 700); usleep(1_600_000); print("moved away:", open())
move(1200, 14); usleep(200_000); scroll(-1); usleep(1_600_000); print("scroll bar:", open()); for _ in 0..<5 { scroll(-3); usleep(50000) }
move(400, 700); usleep(3_600_000); print("moved away:", open())
key(49, [.maskControl, .maskAlternate]); usleep(1_500_000); print("hotkey:", open())
for k in [17, 31, 40] as [CGKeyCode] { key(k) }   // "tok"
usleep(300_000); key(36); usleep(700_000); print("after Return:", open())
move(home.x, home.y)
