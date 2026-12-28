import AppKit
import Carbon.HIToolbox
import Combine

enum HotKey {
    private static var ref: EventHotKeyRef?
    private static var installed = false
    static func update() {
        if let r = ref { UnregisterEventHotKey(r); ref = nil }
        guard Prefs.d.bool(forKey: "hotkey") else { return }
        if !installed {
            installed = true
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                DispatchQueue.main.async { Panels.shared.toggle(.finder) }
                return noErr
            }, 1, &spec, nil, nil)
        }
        RegisterEventHotKey(UInt32(kVK_Space), UInt32(controlKey | optionKey), EventHotKeyID(signature: 0x554E4348, id: 1), GetApplicationEventTarget(), 0, &ref)
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private var status: NSStatusItem!
    private var watchers: [Any] = []
    private var bag: Set<AnyCancellable> = []
    private var hoverSince: Date?
    private let drops = DropWatch()
    private var openAtPress: Surface?

    func applicationDidFinishLaunching(_ n: Notification) {
        Prefs.register()
        // New status items join at the left end, where the notch would swallow
        // this one first. A small preferred position puts it beside the clock.
        let place = "NSStatusItem Preferred Position Undernotch"
        if Prefs.d.object(forKey: place) == nil { Prefs.d.set(1, forKey: place) }
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.autosaveName = "Undernotch"
        let b = status.button!
        b.image = NSImage(systemSymbolName: "chevron.down.square", accessibilityDescription: "Undernotch")
        b.imagePosition = .imageLeading
        b.target = self; b.action = #selector(clicked); b.sendAction(on: [.leftMouseUp, .rightMouseUp])
        Tidy.shared.button = { [weak self] in self?.status.button?.window.map { Coordinates.flip($0.frame) } }
        Model.shared.ownFrames = { [Tidy.shared.button()].compactMap { $0 } + Tidy.shared.frames }
        Model.shared.$hidden.combineLatest(Prefs.d.publisher(for: \.showCount)).receive(on: RunLoop.main).sink { hidden, show in
            b.title = show && !hidden.isEmpty ? " \(hidden.count)" : ""
            b.setAccessibilityLabel("Undernotch, \(hidden.count) hidden")
        }.store(in: &bag)

        watch([.mouseMoved]) { [weak self] _ in self?.moved() }
        watch([.scrollWheel]) { [weak self] e in self?.scrolled(e) }
        watch([.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            // A click on the button closes by itself; closing here too would let it open again.
            if let b = Tidy.shared.button(), b.contains(Coordinates.flip(NSEvent.mouseLocation)) { self?.openAtPress = Panels.shared.open; return }
            if Panels.shared.open != nil, !Panels.shared.contains(NSEvent.mouseLocation) { Panels.shared.closeAll() }
        }
        watch([.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] e in self?.drops.handle(e) }
        drops.changed = { over in
            b.image = NSImage(systemSymbolName: over ? "tray.and.arrow.down.fill" : "chevron.down.square", accessibilityDescription: "Undernotch")
            b.contentTintColor = over ? NSColor(Look.accent) : nil
        }
        HotKey.update()
        Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in MainActor.assumeIsolated { _ = Task { await Model.shared.refresh(full: false) } } }.tolerance = 1
        Task { await Model.shared.refresh(full: true); Tidy.shared.start() }

        let args = CommandLine.arguments
        if args.contains("--demo-only") { Model.shared.only = ["Weather", "Clipboard", "Backups", "Microphone", "Passwords", "Downloads", "Timer", "Notes", "Battery", "WiFi", "Clock", "Calendar", "Messages", "VPN", "Display", "Usage", "Coffee"] }
        if let i = args.firstIndex(of: "--show"), args.count > i + 1 {   // for tests and screenshots
            Panels.shared.pinned = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { args[i + 1] == "settings" ? SettingsWindow.show() : Surface(rawValue: args[i + 1]).map(Panels.shared.show) }
        } else if !Prefs.d.bool(forKey: "welcomed") || !Permissions.canPress {
            Prefs.d.set(true, forKey: "welcomed"); SettingsWindow.show()
        }
        if let i = args.firstIndex(of: "--press"), args.count > i + 1 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) {
                let m = Model.shared
                if let hit = m.hidden.first(where: { m.name($0) == args[i + 1] }) ?? (args[i + 1] == "first" ? m.hidden.first : nil) { m.press(hit) }
            }
        }
    }

    private func watch(_ mask: NSEvent.EventTypeMask, _ act: @escaping @MainActor (NSEvent) -> Void) {
        if let g = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { e in MainActor.assumeIsolated { act(e) } }) { watchers.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { e in MainActor.assumeIsolated { act(e) }; return e }) { watchers.append(l) }
    }

    private func moved() {
        guard let s = Prefs.hover, let area = Model.shared.area, Panels.shared.open == nil,
              area.notch.contains(Coordinates.flip(NSEvent.mouseLocation)), NSEvent.pressedMouseButtons == 0 else { hoverSince = nil; return }
        guard hoverSince == nil else { return }
        let mark = Date(); hoverSince = mark
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            guard self?.hoverSince == mark, Panels.shared.open == nil else { return }
            Panels.shared.show(s, byPointer: true)
        }
    }

    private func scrolled(_ e: NSEvent) {
        guard Prefs.d.bool(forKey: "scroll"), let strip = Model.shared.strip, strip.contains(Coordinates.flip(NSEvent.mouseLocation)) else { return }
        let scale: CGFloat = e.hasPreciseScrollingDeltas ? 1 : 12
        let by = -(abs(e.scrollingDeltaX) > abs(e.scrollingDeltaY) ? e.scrollingDeltaX : e.scrollingDeltaY) * scale
        guard by != 0 else { return }
        if Panels.shared.open == .strip { StripScroll.shared.move(by) } else if Panels.shared.open == nil, e.momentumPhase.isEmpty { Panels.shared.show(.strip, byPointer: true) }
    }

    @objc private func clicked() {
        guard NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true else {
            let was = openAtPress; openAtPress = nil
            was == Prefs.button ? Panels.shared.closeAll() : Panels.shared.toggle(Prefs.button)
            return
        }
        let m = NSMenu()
        m.addItem(withTitle: "Settings…", action: #selector(settings), keyEquivalent: ",").target = self
        m.addItem(withTitle: "Quit Undernotch", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        status.menu = m; status.button?.performClick(nil); status.menu = nil
    }
    @objc private func settings() { SettingsWindow.show() }

    /// undernotch://shelf, strip, notch, finder or settings, for Shortcuts and scripts.
    func application(_ a: NSApplication, open urls: [URL]) {
        for u in urls { if let s = Surface(rawValue: u.host ?? "") { Panels.shared.show(s) } else { SettingsWindow.show() } }
    }
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows: Bool) -> Bool { SettingsWindow.show(); return false }
}

extension UserDefaults { @objc dynamic var showCount: Bool { bool(forKey: "showCount") } }

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
