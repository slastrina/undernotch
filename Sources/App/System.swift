import AppKit
import ApplicationServices
import ScreenCaptureKit

enum Permissions {
    /// Lets Undernotch press items. In the sandbox this is granted to event
    /// posting; the user sees the same Accessibility switch for both.
    static var canPress: Bool { AXIsProcessTrusted() || CGPreflightPostEventAccess() }
    static var canCapture: Bool { CGPreflightScreenCaptureAccess() }
    static func askPress() {
        if !CGRequestPostEventAccess() { open("Privacy_Accessibility") }
    }
    static func askCapture() {
        if !CGRequestScreenCaptureAccess() { open("Privacy_ScreenCapture") }
    }
    private static func open(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }
    static let isSandboxed = ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil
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

enum Scanner {
    static func windows() -> [StatusWindow] {
        let list = CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as? [[String: Any]] ?? []
        let me = getpid()
        return list.compactMap { w in
            guard w[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.statusWindow)),
                  let id = w[kCGWindowNumber as String] as? CGWindowID,
                  let pid = w[kCGWindowOwnerPID as String] as? pid_t, pid != me,
                  let b = w[kCGWindowBounds as String] as? NSDictionary, let frame = CGRect(dictionaryRepresentation: b) else { return nil }
            return StatusWindow(id: id, frame: frame, isOnScreen: w[kCGWindowIsOnscreen as String] as? Bool ?? false, ownerPID: pid,
                                ownerName: w[kCGWindowOwnerName as String] as? String ?? "", title: w[kCGWindowName as String] as? String ?? "")
        }
    }

    /// The same item where it is at this moment.
    static func now(_ i: MenuItem) -> MenuItem? {
        guard let w = windows().first(where: { $0.id == i.id }) else { return nil }
        var i = i; i.frame = w.frame; i.isDrawn = w.isOnScreen; return i
    }

    /// Menus, popovers and panels other apps show just below the menu bar.
    static func dropdowns() -> Set<CGWindowID> {
        let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
        return Set(list.compactMap { w in
            guard let layer = w[kCGWindowLayer as String] as? Int, layer > 0, w[kCGWindowOwnerPID as String] as? pid_t != getpid(),
                  let b = w[kCGWindowBounds as String] as? NSDictionary, let f = CGRect(dictionaryRepresentation: b), f.minY > 10, f.minY < 80 else { return nil }
            return w[kCGWindowNumber as String] as? CGWindowID
        })
    }

    /// Windows and extras from the same moment: when the bar moved in between,
    /// names would go to the wrong items.
    static func look() -> (windows: [StatusWindow], extras: [ExtraInfo]) {
        var windows = windows()
        for _ in 0..<4 {
            let extras = extras().map(\.info), after = Self.windows()
            if after.map(\.frame) == windows.map(\.frame) { return (windows, extras) }
            windows = after
            usleep(150_000)
        }
        return (windows, [])
    }

    /// Asks every app for its status items at once, because one that never
    /// answers would otherwise hold up the rest. Empty in the sandbox.
    static func extras() -> [(info: ExtraInfo, element: AXUIElement)] {
        guard AXIsProcessTrusted(), !Permissions.isSandboxed else { return [] }
        let apps = NSWorkspace.shared.runningApplications.filter { $0.processIdentifier != getpid() }
        var found: [(ExtraInfo, AXUIElement)] = []
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: apps.count) { i in
            let app = apps[i]
            let root = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(root, 0.25)
            guard let bar: AXUIElement = value(root, "AXExtrasMenuBar"), let kids: [AXUIElement] = value(bar, kAXChildrenAttribute) else { return }
            for kid in kids {
                guard let v: AXValue = value(kid, "AXFrame") else { continue }
                var frame = CGRect.zero
                guard AXValueGetValue(v, .cgRect, &frame), frame.width > 0 else { continue }
                let own: String? = value(kid, kAXDescriptionAttribute)
                let app = app.localizedName
                let name = kids.count > 1 && own?.isEmpty == false ? own! : app ?? own ?? "Item"
                lock.withLock { found.append((ExtraInfo(frame: frame, name: name, pid: apps[i].processIdentifier), kid)) }
            }
        }
        return found
    }

    static func value<T>(_ e: AXUIElement, _ key: String) -> T? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, key as CFString, &v) == .success else { return nil }
        return v as? T
    }
}

enum Presser {
    /// Opens the item's own menu. May block for as long as an app keeps its
    /// menu open, so never call it on the main thread.
    static func press(_ item: MenuItem, right: Bool) {
        if right { item.isDrawn ? rightClick(item) : click(item, flags: .maskControl); return }
        // Before macOS 26 apps own their items, and Accessibility is the sure way.
        if #unavailable(macOS 26), let e = Scanner.extras().first(where: { item.frame.contains(CGPoint(x: $0.info.frame.midX, y: $0.info.frame.midY)) })?.element {
            let r = AXUIElementPerformAction(e, kAXPressAction as CFString)
            // A timeout means the app is busy showing its menu.
            if r == .success || r == .cannotComplete { return }
        }
        click(item)
    }

    /// A left click addressed to the item's window. It works where no pointer
    /// can reach: macOS keeps the windows it does not draw, further left.
    static func click(_ item: MenuItem, flags: CGEventFlags = []) {
        for type in [CGEventType.leftMouseDown, .leftMouseUp] {
            guard let e = event(type, item) else { return }
            e.flags = flags
            e.postToPid(item.ownerPID)
            usleep(20_000)
        }
    }

    /// macOS passes a right-click on only when it is a real one, on an item it
    /// draws. The pointer goes there and straight back.
    static func rightClick(_ item: MenuItem) {
        let home = CGEvent(source: nil)?.location
        for type in [CGEventType.rightMouseDown, .rightMouseUp] {
            event(type, item)?.post(tap: .cgSessionEventTap)
            usleep(20_000)
        }
        if let home { CGWarpMouseCursorPosition(home) }
    }

    private static func event(_ type: CGEventType, _ item: MenuItem) -> CGEvent? {
        let right = type == .rightMouseDown || type == .rightMouseUp
        let e = CGEvent(mouseEventSource: CGEventSource(stateID: .hidSystemState), mouseType: type,
                        mouseCursorPosition: CGPoint(x: item.frame.midX, y: item.frame.midY), mouseButton: right ? .right : .left)
        e?.setIntegerValueField(.mouseEventClickState, value: 1)
        for field in [CGEventField.mouseEventWindowUnderMousePointer, .mouseEventWindowUnderMousePointerThatCanHandleThisEvent, CGEventField(rawValue: 0x33)].compactMap({ $0 }) {
            e?.setIntegerValueField(field, value: Int64(item.id))
        }
        e?.setIntegerValueField(.eventTargetUnixProcessID, value: Int64(item.ownerPID))
        return e
    }
}

struct Icon { var image: NSImage; var print: Fingerprint }

enum Capture {
    static func icons(_ items: [MenuItem]) async -> [CGWindowID: Icon] {
        guard Permissions.canCapture,
              let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false) else { return [:] }
        let byID = Dictionary(content.windows.map { ($0.windowID, $0) }, uniquingKeysWith: { a, _ in a })
        return await withTaskGroup(of: (CGWindowID, Icon)?.self) { group in
            for item in items {
                guard let w = byID[item.id] else { continue }
                group.addTask {
                    let c = SCStreamConfiguration()
                    c.width = Int(item.frame.width * 2); c.height = Int(item.frame.height * 2)
                    c.showsCursor = false; c.backgroundColor = .clear
                    guard let cg = try? await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: w), configuration: c) else { return nil }
                    return prepare(cg, width: item.frame.width).map { (item.id, $0) }
                }
            }
            var out: [CGWindowID: Icon] = [:]
            for await r in group { if let r { out[r.0] = r.1 } }
            return out
        }
    }

    /// Crops the empty margins, and turns a dark one-colour glyph (from a
    /// light menu bar) white, since every Undernotch surface is dark.
    static func prepare(_ cg: CGImage, width: CGFloat) -> Icon? {
        let w = cg.width, h = cg.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        var minX = w, maxX = -1, light = 0, colour = 0, count = 0
        for y in 0..<h { for x in 0..<w {
            let i = (y * w + x) * 4, a = Int(px[i + 3])
            guard a > 40 else { continue }
            minX = min(minX, x); maxX = max(maxX, x)
            let r = Int(px[i]) * 255 / a, g = Int(px[i + 1]) * 255 / a, b = Int(px[i + 2]) * 255 / a
            count += 1; light += (r + g + b) / 3; colour += max(r, g, b) - min(r, g, b)
        } }
        guard count > 0 else { return nil }
        if light / count < 110 && colour / count < 24 {
            for i in stride(from: 0, to: px.count, by: 4) { px[i] = px[i + 3]; px[i + 1] = px[i + 3]; px[i + 2] = px[i + 3] }
        }
        guard let whole = ctx.makeImage(), let cut = whole.cropping(to: CGRect(x: minX, y: 0, width: maxX - minX + 1, height: h)) else { return nil }
        var small = [UInt8](repeating: 0, count: 256)
        for sy in 0..<16 { for sx in 0..<16 {
            let x = minX + (maxX - minX) * sx / 15, y = (h - 1) * sy / 15
            small[sy * 16 + sx] = px[(y * w + x) * 4 + 3]
        } }
        return Icon(image: NSImage(cgImage: cut, size: NSSize(width: CGFloat(cut.width) / 2, height: CGFloat(h) / 2)), print: Fingerprint(alpha: small, width: Int(width)))
    }
}
