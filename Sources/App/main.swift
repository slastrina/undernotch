import AppKit
import Combine

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private var status: NSStatusItem!
    private var watchers: [Any] = []
    private var bag: Set<AnyCancellable> = []
    private var hoverSince: Date?
    private var drops: DropWatch { Model.shared.drops }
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
        Model.shared.$hidden.combineLatest(Prefs.d.publisher(for: \.showCount)).receive(on: RunLoop.main).sink { hidden, show in
            b.title = show && !hidden.isEmpty ? " \(hidden.count)" : ""
            b.setAccessibilityLabel("Undernotch, \(hidden.count) hidden")
        }.store(in: &bag)

        watch([.mouseMoved]) { [weak self] _ in self?.moved() }
        watch([.scrollWheel]) { [weak self] e in self?.scrolled(e) }
        watch([.leftMouseDragged, .leftMouseUp, .flagsChanged]) { [weak self] e in self?.drops.handle(e) }
        watch([.leftMouseDown, .rightMouseDown]) { [weak self] e in
            self?.drops.handle(e)
            // A click on the button closes by itself; closing here too would let it open again.
            if let b = Tidy.shared.button(), b.contains(Coordinates.flip(NSEvent.mouseLocation)) { self?.openAtPress = Panels.shared.open; return }
            // With ⌘ held it may be an icon on its way into the view.
            if self?.drops.isDragging == true { return }
            if Panels.shared.open != nil, !Panels.shared.pinned, !Panels.shared.contains(NSEvent.mouseLocation) { Panels.shared.closeAll() }
        }
        drops.changed = { over in
            b.image = NSImage(systemSymbolName: over ? "tray.and.arrow.down.fill" : "chevron.down.square", accessibilityDescription: "Undernotch")
            b.contentTintColor = over || Welcome.shared.pointing ? NSColor(Look.accent) : nil
        }
        Welcome.shared.$pointing.sink { b.contentTintColor = $0 ? NSColor(Look.accent) : nil }.store(in: &bag)
        // A view opened by pointing has no keyboard, so Esc is only seen from outside.
        watch([.keyDown]) { e in if e.keyCode == 53, Panels.shared.open != nil, !Panels.shared.hasKeys { Panels.shared.closeAll() } }
        HotKey.update()
        Updates.shared.start()
        Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in MainActor.assumeIsolated { _ = Task { await Model.shared.refresh(); await Model.shared.learn(); await Model.shared.freshen() } } }.tolerance = 1
        Task { await Model.shared.refresh(full: true); await Tidy.shared.start(); await Model.shared.learn() }

        let args = CommandLine.arguments
        if args.contains("--demo-only") { Model.shared.demoOnly = true }
        if let i = args.firstIndex(of: "--show"), args.count > i + 1 {   // for tests and screenshots
            Panels.shared.pinned = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { Self.show(args[i + 1]) }
        } else if !Prefs.d.bool(forKey: "welcomed") { Welcome.shared.show() } else if !Permissions.canPress { SettingsWindow.show() }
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
        let m = NSMenu(), updates = Updates.shared
        if let v = updates.available {
            m.addItem(withTitle: "Update Available: \(v)…", action: #selector(update), keyEquivalent: "").target = self
            m.addItem(.separator())
        }
        m.addItem(withTitle: "How Undernotch Works…", action: #selector(guide), keyEquivalent: "").target = self
        m.addItem(withTitle: "Settings…", action: #selector(settings), keyEquivalent: ",").target = self
        if !Model.shared.hidden.isEmpty { m.addItem(withTitle: "Refresh Icons", action: #selector(freshen), keyEquivalent: "").target = self }
        if updates.available == nil { m.addItem(withTitle: "Check for Updates…", action: #selector(update), keyEquivalent: "").target = self }
        m.addItem(.separator())
        m.addItem(withTitle: "Quit Undernotch", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        status.menu = m; status.button?.performClick(nil); status.menu = nil
    }
    @objc private func settings() { SettingsWindow.show() }
    @objc private func guide() { Welcome.shared.show() }
    @objc private func update() { Updates.shared.check() }
    @objc private func freshen() { Task { await Model.shared.takePictures() } }

    private static func show(_ name: String) {
        if let s = Surface(rawValue: name) { Panels.shared.show(s) } else if name == "welcome" { Welcome.shared.show() } else { SettingsWindow.show() }
    }

    /// undernotch://shelf, strip, notch, finder, settings or welcome, for Shortcuts and scripts.
    func application(_ a: NSApplication, open urls: [URL]) {
        for u in urls { Self.show(u.host ?? "") }
    }
    func applicationShouldTerminate(_ a: NSApplication) -> NSApplication.TerminateReply { Welcome.shared.quitting = true; return .terminateNow }
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows: Bool) -> Bool { SettingsWindow.show(); return false }
}

extension UserDefaults { @objc dynamic var showCount: Bool { bool(forKey: "showCount") } }

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
