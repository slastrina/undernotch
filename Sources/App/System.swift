import AppKit
import ApplicationServices
import ScreenCaptureKit

enum Permissions {
    static var canPress: Bool { AXIsProcessTrusted() }
    static var canCapture: Bool { CGPreflightScreenCaptureAccess() }
    static func askPress() {
        if !AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) { open("Privacy_Accessibility") }
    }
    static func askCapture() {
        if !CGRequestScreenCaptureAccess() { open("Privacy_ScreenCapture") }
    }
    private static func open(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }
}

extension NotchArea {
    /// The notched display, if one is attached and on.
    static var current: NotchArea? {
        guard let s = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }),
              let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea else { return nil }
        let f = Coordinates.flip(s.frame)
        return NotchArea(screen: f, notch: CGRect(x: l.maxX, y: f.minY, width: r.minX - l.maxX, height: s.safeAreaInsets.top))
    }
}

enum Coordinates {
    /// Between AppKit's bottom-left and the window server's top-left origin.
    static func flip(_ r: CGRect) -> CGRect {
        let h = NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: r.minX, y: h - r.maxY, width: r.width, height: r.height)
    }
    static func flip(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: (NSScreen.screens.first?.frame.height ?? 0) - p.y) }
}

/// Since macOS 27 one process, MenuBarAgent, draws the whole menu bar. It lists
/// every item through Accessibility, also those it hides, and can press them.
enum Scanner {
    static let agentID = "com.apple.MenuBarAgent"
    private static let lock = NSLock()
    private static var elements: [String: AXUIElement] = [:]
    private static var more: AXUIElement?

    /// The bar on this display now. Takes some 25 ms.
    static func read(_ area: NotchArea, divider: CGRect?) -> Bar? {
        guard AXIsProcessTrusted(), let agent = NSRunningApplication.runningApplications(withBundleIdentifier: agentID).first else { return nil }
        let root = AXUIElementCreateApplication(agent.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 1)
        let windows: [AXUIElement] = value(root, kAXWindowsAttribute) ?? []
        guard let window = windows.first(where: { frame($0).map { abs($0.minX - area.screen.minX) < 2 && abs($0.minY - area.screen.minY) < 2 } == true }),
              let groups: [AXUIElement] = value(window, kAXChildrenAttribute) else { return nil }
        var found: [(entry: BarEntry, element: AXUIElement)] = [], button: AXUIElement?
        for g in groups {
            guard let f = frame(g), f.width > 1 else { continue }
            let id: String = value(g, kAXIdentifierAttribute) ?? ""
            if id.hasPrefix("menu-bar-overflow-indicator") { found.append((BarEntry(kind: .more(open: id.hasSuffix("expanded")), frame: f), g)); button = g; continue }
            guard var item = (value(g, kAXChildrenAttribute) as [AXUIElement]?)?.first, !id.hasPrefix("live-activity") else { continue }
            var pid: pid_t = 0
            AXUIElementGetPid(item, &pid)
            // Asking our own process here would wait for ourselves.
            if pid == getpid() { found.append((BarEntry(kind: .own, frame: f), item)); continue }
            if pid == agent.processIdentifier {
                var name: String?
                for _ in 0..<3 {
                    name = (value(item, kAXIdentifierAttribute) as String?).flatMap { $0.hasPrefix("com.apple.menuextra.") ? String($0.dropFirst(20)) : nil }
                    guard name == nil, let next = (value(item, kAXChildrenAttribute) as [AXUIElement]?)?.first else { break }
                    item = next
                }
                if let name { found.append((BarEntry(kind: .system(name), frame: f), item)) }
                continue
            }
            let app = NSRunningApplication(processIdentifier: pid)
            found.append((BarEntry(kind: .app, frame: f, pid: pid, appName: app?.localizedName, bundleID: app?.bundleIdentifier), item))
        }
        // Only apps with several items need to be asked what each is called.
        let count = Dictionary(found.map { ($0.entry.pid, 1) }, uniquingKeysWith: +)
        for i in found.indices where found[i].entry.kind == .app && count[found[i].entry.pid]! > 1 {
            AXUIElementSetMessagingTimeout(found[i].element, 0.25)
            let title: String? = value(found[i].element, kAXTitleAttribute), about: String? = value(found[i].element, kAXDescriptionAttribute)
            found[i].entry.label = [about, title].compactMap { $0 }.first { !$0.isEmpty } ?? ""
        }
        let bar = Bar(found.map(\.entry), divider: divider)
        lock.withLock {
            more = button
            elements = [:]
            for i in bar.items {
                elements[i.id] = found.first { $0.entry.frame == i.frame && (i.isSystem ? $0.entry.kind == .system(i.id) : $0.entry.pid == i.appPID) && (i.isDrawn || !used($0.element)) }?.element
            }
        }
        return bar
    }

    /// Items of one app stacked behind the « share a frame, so each element is given out once.
    private static func used(_ e: AXUIElement) -> Bool { elements.values.contains { CFEqual($0, e) } }

    static func element(_ i: MenuItem) -> AXUIElement? { lock.withLock { elements[i.id] } }

    /// Presses the « or ».
    static func toggleMore() { if let e = lock.withLock({ more }) { AXUIElementPerformAction(e, kAXPressAction as CFString) } }

    /// Menus, popovers and panels other apps show just below the menu bar.
    static func dropdowns() -> Set<CGWindowID> {
        let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
        return Set(list.compactMap { w in
            guard let layer = w[kCGWindowLayer as String] as? Int, layer > 0, w[kCGWindowOwnerPID as String] as? pid_t != getpid(),
                  let b = w[kCGWindowBounds as String] as? NSDictionary, let f = CGRect(dictionaryRepresentation: b), f.minY > 10, f.minY < 80 else { return nil }
            return w[kCGWindowNumber as String] as? CGWindowID
        })
    }

    private static func frame(_ e: AXUIElement) -> CGRect? {
        var f = CGRect.zero
        guard let v: AXValue = value(e, "AXFrame"), AXValueGetValue(v, .cgRect, &f) else { return nil }
        return f
    }

    private static func value<T>(_ e: AXUIElement, _ key: String) -> T? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, key as CFString, &v) == .success else { return nil }
        return v as? T
    }
}

enum Presser {
    /// Opens the item's own menu, also while macOS hides it. May block for as
    /// long as the app keeps its menu open, so never call it on the main thread.
    static func press(_ i: MenuItem) {
        guard let e = Scanner.element(i) else { return }
        AXUIElementSetMessagingTimeout(e, 1)
        AXUIElementPerformAction(e, kAXPressAction as CFString)
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var covered: [URL: Bool] = [:]

    /// Tauri lays a view of its own over the menu bar button. It sees real clicks only; a press reports success and
    /// does nothing. Nothing in the bar tells such an item apart, but its app's program names the view.
    static func needsClick(_ i: MenuItem) -> Bool {
        guard let pid = i.appPID, let app = NSRunningApplication(processIdentifier: pid), let program = app.executableURL else { return false }
        if let known = lock.withLock({ covered[program] }) { return known }
        let found = (try? Data(contentsOf: program, options: .alwaysMapped))?.range(of: Data("TaoTrayTarget".utf8)) != nil
        lock.withLock { covered[program] = found }
        return found
    }

    /// A real click: the pointer goes there and straight back. Right-clicks have no other way.
    static func click(_ i: MenuItem, right: Bool) {
        let home = CGEvent(source: nil)?.location, at = CGPoint(x: i.frame.midX, y: i.frame.midY)
        for type in right ? [CGEventType.rightMouseDown, .rightMouseUp] : [.leftMouseDown, .leftMouseUp] {
            CGEvent(mouseEventSource: CGEventSource(stateID: .hidSystemState), mouseType: type, mouseCursorPosition: at, mouseButton: right ? .right : .left)?.post(tap: .cghidEventTap)
            usleep(30_000)
        }
        if let home { CGWarpMouseCursorPosition(home) }
    }
}

enum Capture {
    /// Cuts the icons that show out of one picture of the bar.
    static func icons(_ items: [MenuItem], in area: NotchArea) async -> [String: NSImage] {
        guard Permissions.canCapture,
              let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false),
              let w = content.windows.first(where: { $0.owningApplication?.bundleIdentifier == Scanner.agentID && abs($0.frame.minX - area.screen.minX) < 2 && abs($0.frame.minY - area.screen.minY) < 2 && $0.frame.width >= area.screen.width - 2 }) else { return [:] }
        let filter = SCContentFilter(desktopIndependentWindow: w), scale = CGFloat(filter.pointPixelScale)
        let c = SCStreamConfiguration()
        c.width = Int(w.frame.width * scale); c.height = Int(w.frame.height * scale)
        c.showsCursor = false; c.backgroundColor = .clear
        guard let all = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: c) else { return [:] }
        var out: [String: NSImage] = [:]
        for i in items where i.isDrawn {
            let r = CGRect(x: (i.frame.minX - w.frame.minX) * scale, y: 0, width: i.frame.width * scale, height: CGFloat(all.height))
            if let cut = all.cropping(to: r) { out[i.id] = prepare(cut, scale: scale) }
        }
        return out
    }

    /// Crops the empty margins, and turns a dark one-colour glyph (from a
    /// light menu bar) white, since every Undernotch surface is dark. The same for
    /// the black parts of a coloured one, such as the text beside it, unless it has white as well.
    static func prepare(_ cg: CGImage, scale: CGFloat) -> NSImage? {
        let w = cg.width, h = cg.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        var minX = w, maxX = -1, light = 0, colour = 0, count = 0, white = 0
        for y in 0..<h { for x in 0..<w {
            let i = (y * w + x) * 4, a = Int(px[i + 3])
            guard a > 40 else { continue }
            minX = min(minX, x); maxX = max(maxX, x)
            let r = Int(px[i]) * 255 / a, g = Int(px[i + 1]) * 255 / a, b = Int(px[i + 2]) * 255 / a
            if min(r, g, b) > 200, a > 200 { white += 1 }
            count += 1; light += (r + g + b) / 3; colour += max(r, g, b) - min(r, g, b)
        } }
        guard count > 0 else { return nil }
        if light / count < 110 && colour / count < 24 {
            for i in stride(from: 0, to: px.count, by: 4) { px[i] = px[i + 3]; px[i + 1] = px[i + 3]; px[i + 2] = px[i + 3] }
        } else if white * 50 < count, count * 2 < (maxX - minX + 1) * h {   // not a tile that fills its place
            for i in stride(from: 0, to: px.count, by: 4) where px[i + 3] > 0 {
                let a = Int(px[i + 3]), r = Int(px[i]) * 255 / a, g = Int(px[i + 1]) * 255 / a, b = Int(px[i + 2]) * 255 / a
                if max(r, g, b) < 110, max(r, g, b) - min(r, g, b) < 40 { px[i] = px[i + 3]; px[i + 1] = px[i + 3]; px[i + 2] = px[i + 3] }
            }
        }
        guard let whole = ctx.makeImage(), let cut = whole.cropping(to: CGRect(x: minX, y: 0, width: maxX - minX + 1, height: h)) else { return nil }
        return NSImage(cgImage: cut, size: NSSize(width: CGFloat(cut.width) / scale, height: CGFloat(h) / scale))
    }
}
