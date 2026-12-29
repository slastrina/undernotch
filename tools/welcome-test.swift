// Goes through the welcome window of a running development build by pressing its buttons, with a picture of each step in build/welcome:
// swiftc -o build/welcome-test tools/welcome-test.swift && build/welcome-test <pid> [pictures per step]
import AppKit
let pid = pid_t(CommandLine.arguments[1])!, shots = Int(CommandLine.arguments.dropFirst(2).first ?? "") ?? 1
func ax(_ e: AXUIElement, _ k: String) -> CFTypeRef? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v : nil }
func all(_ e: AXUIElement) -> [AXUIElement] { [e] + ((ax(e, "AXChildren") as? [AXUIElement]) ?? []).flatMap(all) }
func windows() -> [AXUIElement] { ax(AXUIElementCreateApplication(pid), "AXWindows") as? [AXUIElement] ?? [] }
func window() -> AXUIElement? { windows().first { ax($0, "AXTitle") as? String == "Welcome to Undernotch" } }
func press(_ names: [String]) -> Bool {
    guard let w = window(), let b = all(w).first(where: { ax($0, "AXRole") as? String == "AXButton" && names.contains((ax($0, "AXTitle") as? String ?? "") + (ax($0, "AXDescription") as? String ?? "")) }) else { return false }
    return AXUIElementPerformAction(b, "AXPress" as CFString) == .success
}
func number() -> Int? {
    (CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as! [[String: Any]]).first { $0["kCGWindowOwnerPID"] as? Int == Int(pid) && $0["kCGWindowLayer"] as? Int == 0 }?["kCGWindowNumber"] as? Int
}
try? FileManager.default.createDirectory(atPath: "build/welcome", withIntermediateDirectories: true)
for step in 1...5 {
    guard let w = window(), let n = number() else { print("no window at step", step); exit(1) }
    print("step \(step):", all(w).compactMap { (ax($0, "AXValue") as? String) ?? (ax($0, "AXTitle") as? String) }.filter { !$0.isEmpty }.joined(separator: " | "))
    for s in 0..<shots {
        usleep(700_000)
        let p = Process(); p.launchPath = "/usr/sbin/screencapture"; p.arguments = ["-x", "-o", "-l\(n)", "build/welcome/\(step)-\(s).png"]; p.launch(); p.waitUntilExit()
    }
    if step < 5 { print(press(["Continue", "Skip"]) ? "" : "no button", terminator: ""); usleep(500_000) }
}
print("done:", press(["Done"])); usleep(600_000)
print("window", window() == nil ? "closed" : "still open")
