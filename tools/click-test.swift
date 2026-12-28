// Opens a running Undernotch's view from its button and clicks its first two icons, left and right:
// build/clicks 40 & build/…/Undernotch -hide YES -keep 4 -button shelf|notch & build/clicktest
import AppKit
let src = CGEventSource(stateID: .hidSystemState), home = CGEvent(source: nil)!.location
func ws() -> [[String: Any]] { CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as! [[String: Any]] }
func rect(_ w: [String: Any]) -> CGRect { CGRect(dictionaryRepresentation: w["kCGWindowBounds"] as! NSDictionary)! }
func view() -> CGRect? { ws().first { $0["kCGWindowOwnerName"] as? String == "Undernotch" && $0["kCGWindowLayer"] as? Int == 101 }.map(rect) }
func click(_ p: CGPoint, right: Bool = false) {
    for t in right ? [CGEventType.mouseMoved, .rightMouseDown, .rightMouseUp] : [.mouseMoved, .leftMouseDown, .leftMouseUp] {
        CGEvent(mouseEventSource: src, mouseType: t, mouseCursorPosition: p, mouseButton: right ? .right : .left)!.post(tap: .cghidEventTap); usleep(40_000) }
}
for (n, right) in [(0, false), (1, false), (0, true), (1, true)] {
    let b = ws().filter { $0["kCGWindowName"] as? String == "Undernotch" && $0["kCGWindowLayer"] as? Int == 25 }.map(rect).max { $0.minX < $1.minX }!
    click(CGPoint(x: b.midX, y: 16)); let t = Date()
    while view() == nil, Date().timeIntervalSince(t) < 2 { usleep(10_000) }
    print(String(format: "view open after %.2f s", Date().timeIntervalSince(t))); usleep(700_000)
    guard let v = view() else { print("no view"); continue }
    let notch = v.minY < 5
    click(CGPoint(x: v.minX + (notch ? 60 + 116 * CGFloat(n) : 24 + 44 * CGFloat(n)), y: notch ? 74 : v.midY), right: right)
    print(String(format: "%.3f", Date().timeIntervalSince1970), "clicked icon", n, right ? "RIGHT" : "left"); fflush(stdout)
    usleep(500_000)
    for w in ws() where w["kCGWindowOwnerName"] as? String == "clicks" { print("   its window:", rect(w)) }
    usleep(2_900_000)
}
CGWarpMouseCursorPosition(home)
