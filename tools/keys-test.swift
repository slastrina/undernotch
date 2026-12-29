// Opens a running Undernotch's views with its shortcut and drives them with real keys:
// build/demo 90 & build/…/Undernotch -hide YES -keep 4 -shortcutView shelf & then:
// mkdir -p build/k && cp tools/keys-test.swift build/k/main.swift && swiftc -o build/keys tools/bar.swift build/k/main.swift && build/keys
import AppKit
let src = CGEventSource(stateID: .hidSystemState)
func view() -> String {
    let w = (CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as! [[String: Any]]).first { $0["kCGWindowOwnerName"] as? String == "Undernotch" && $0["kCGWindowLayer"] as? Int == 101 }
    guard let w else { return "closed" }
    let r = CGRect(dictionaryRepresentation: w["kCGWindowBounds"] as! NSDictionary)!
    return "open \(Int(r.width))x\(Int(r.height))"
}
func key(_ k: CGKeyCode, _ f: CGEventFlags = []) { for d in [true, false] { let e = CGEvent(keyboardEventSource: src, virtualKey: k, keyDown: d)!; e.flags = f; e.post(tap: .cghidEventTap); usleep(30_000) }; usleep(150_000) }
func shot(_ n: String) { let p = Process(); p.launchPath = "/usr/sbin/screencapture"; p.arguments = ["-x", "-R700,0,1028,420", "build/keys-\(n).png"]; p.launch(); p.waitUntilExit() }
let hot: CGEventFlags = [.maskControl, .maskAlternate]
key(49, hot); usleep(900_000); print("shortcut:", view())
key(124); key(124); shot("right2"); print("two to the right:", view())
key(53); usleep(400_000); print("Esc:", view())
key(49, hot); usleep(900_000); key(124); key(36); usleep(900_000); print("second item, Return:", view()); shot("return")
usleep(3_000_000)
let s = NSScreen.screens.first { $0.safeAreaInsets.top > 0 }!, x = (s.auxiliaryTopLeftArea!.maxX + s.auxiliaryTopRightArea!.minX) / 2
let home = CGEvent(source: nil)!.location
func move(_ x: CGFloat, _ y: CGFloat) { CGEvent(mouseEventSource: src, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: x, y: y), mouseButton: .left)!.post(tap: .cghidEventTap) }
move(400, 600); usleep(200_000); move(x, 14); usleep(1_200_000); print("pointing at the notch:", view()); shot("notch")
key(53); usleep(400_000); print("Esc:", view())
move(home.x, home.y)
