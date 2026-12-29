import AppKit

/// An invisible status item that hides everything to its left. Stretched until
/// nothing left of it fits beside the notch, it makes macOS put those items
/// behind its «, where every view finds them like items that did not fit.
@MainActor final class Tidy: ObservableObject {
    static let shared = Tidy()
    /// While arranging, the divider is a visible bar and hides nothing.
    @Published var arranging = false { didSet { if arranging != oldValue { fit() } } }
    @Published private(set) var busy = false
    /// How many icons were hidden and brought back by dragging, for the welcome window.
    @Published private(set) var hides = 0
    @Published private(set) var shows = 0
    private var item: NSStatusItem?
    private var length = Layout.dividerLength
    /// Where the divider's right end was when its length was last worked out.
    private var right: CGFloat = 0
    private var extra: CGFloat = 0
    private var changed = Date.distantPast
    /// How many icons each tried position kept, and with which icons.
    private var seen: [Double: Int] = [:]
    private var seenIDs: [String] = []
    /// The Undernotch button must stay to the right, or it would hide itself.
    var button: () -> CGRect? = { nil }

    var frame: CGRect? { item?.button?.window.map { Coordinates.flip($0.frame) } }

    /// macOS remembers every name's last place, even after a reinstall, so none is used twice.
    private var name: String { Prefs.d.string(forKey: "dividerName") ?? "" }
    private func key(_ name: String) -> String { "NSStatusItem Preferred Position \(name)" }

    func start() async {
        guard Prefs.d.bool(forKey: "hide") else { return }
        if Prefs.d.object(forKey: key(name)) == nil { await place(keep: Prefs.d.integer(forKey: "keep")) } else {
            make()
            _ = await landed()
            Model.shared.close()   // left open, macOS's « would show what is to be hidden
            await Model.shared.refresh()
        }
    }

    /// Follows the switch in Settings.
    func update() async {
        let on = Prefs.d.bool(forKey: "hide")
        guard on != (item != nil), !busy else { return }
        if on { await place(keep: Prefs.d.integer(forKey: "keep")) } else {
            arranging = false; remove()
            try? await Task.sleep(for: .milliseconds(500))
            await Model.shared.refresh(full: true)
        }
    }

    private func make() {
        let s = NSStatusBar.system.statusItem(withLength: Layout.dividerLength)
        s.autosaveName = name
        s.button?.setAccessibilityLabel("Undernotch divider")
        item = s; right = 0
        // Only a change of length puts it in its final place.
        length = Layout.dividerLength + 1
        Task { try? await Task.sleep(for: .milliseconds(120)); if item === s, length == Layout.dividerLength + 1 { s.length = length } }
    }

    private func remove() { if let item { NSStatusBar.system.removeStatusItem(item) }; item = nil }

    /// Moves the divider so that `keep` items stay to its right. macOS sorts
    /// by saved positions that other apps keep private, so this tries one,
    /// looks where the divider landed, and narrows the range.
    func place(keep: Int) async {
        guard !busy else { return }
        busy = true
        let keep = min(keep, Model.shared.look().items.filter { !$0.isSystem }.count)
        for _ in 0..<2 {
            await search(keep: keep)
            // An app that opened or quit meanwhile would have spoiled the count.
            if Model.shared.look().kept == keep { break }
        }
        busy = false
        Model.shared.close()
        await Model.shared.refresh(full: true)
    }

    private func search(keep: Int) async {
        let bar = Model.shared.look(), items = bar.items
        // What earlier tries showed holds until the icons change.
        let ids = items.map(\.id)
        if ids != seenIDs { seen = [:]; seenIDs = ids }
        var low = seen.filter { $0.value < keep }.keys.max() ?? 0, high = seen.filter { $0.value > keep }.keys.min() ?? 4000
        if low >= high { seen = [:]; low = 0; high = 4000 }
        var guesses = seen.filter { $0.value == keep }.keys.sorted().prefix(1).map { $0 }
        // The place it has now works, so start from there: an item's width per item.
        if bar.behind != nil, let at = Prefs.d.object(forKey: key(name)) as? Double {
            guesses.append(at + Layout.width(items, from: bar.kept, to: keep))
        }
        guesses.append(Layout.position(items, keep: keep))
        guesses.removeAll { $0 <= low || $0 >= high }
        var guess = guesses.isEmpty ? (high < 4000 ? (low + high) / 2 : low + 42) : guesses.removeFirst(), step = 42.0
        var best: (off: Int, at: Double)?, widened = false
        for _ in 0..<18 {
            guard let kept = await attempt(guess) else { break }
            seen[guess] = kept
            let off = abs(kept - keep)
            if kept >= 0, best.map({ off < $0.off }) ?? true { best = (off, guess) }
            if off == 0 { break }
            if kept < keep { low = guess } else { high = guess }
            if high - low < 2 {
                // A reading from the middle of a move was wrong. Look on, once.
                guard !widened else { break }
                widened = true; seen = [:]; step = 42
                if kept < keep { high = 4000 } else { low = 0 }
            }
            if let i = guesses.firstIndex(where: { $0 > low + 4 && $0 < high - 4 }) { guess = guesses.remove(at: i) }
            else if low > 0, high < 4000 { guess = (low + high) / 2 }
            else { guess = min(max(1, guess + step * Double(keep - kept)), 3999); step *= 2 }
        }
        if let best, best.off > 0 { _ = await attempt(best.at) }
    }

    /// How many items are right of a divider put at this position, or -1 when
    /// it would hide our own button.
    private func attempt(_ position: Double) async -> Int? {
        remove()
        Prefs.d.removeObject(forKey: key(name))
        Prefs.d.set("Divider-\(UUID().uuidString.prefix(8))", forKey: "dividerName")
        Prefs.d.set(position, forKey: key(name))
        make()
        return await landed()
    }

    /// How many icons are right of the divider once macOS is done moving it: up
    /// to 0.75 s after a change, with a pause on the way (measured, see SPEC.md).
    private func landed() async -> Int? {
        try? await Task.sleep(for: .milliseconds(700))
        var last: Bar?, same = 0
        for _ in 0..<30 {
            try? await Task.sleep(for: .milliseconds(60))
            let bar = Model.shared.look()
            guard bar.behind != nil else { continue }
            same = bar == last ? same + 1 : 0; last = bar
            guard same >= 2 else { continue }
            if let b = button(), let f = frame, b.midX < f.midX { return -1 }
            return bar.kept
        }
        return nil
    }

    /// Gives the divider the length it needs where it is now.
    func fit() {
        guard let item, !busy else { return }
        item.button?.title = arranging ? "|" : ""
        var want = Layout.dividerLength
        if !arranging {
            let bar = Model.shared.bar
            guard let area = Model.shared.area, let f = frame, bar.behind != nil, !bar.isOpen, changed.timeIntervalSinceNow < -0.6 else { return }
            // Its end moves by a few points as it goes behind the «.
            if abs(f.maxX - right) > 12 { right = f.maxX; extra = 0 } else if bar.leaks(in: area), extra < 92 { extra += 23 }
            want = Layout.stretch(right: right, in: area, extra: extra)
        } else { right = 0 }
        guard abs(want - length) > 2 else { return }
        length = want; item.length = want; changed = Date()
        Task { try? await Task.sleep(for: .milliseconds(700)); await Model.shared.refresh(); await Model.shared.learn() }
    }

    /// Moves an item behind the divider the way a person would, with a ⌘-drag.
    /// macOS offers no other way to move another app's item.
    func hide(_ i: MenuItem) async {
        guard Permissions.canPress else { SettingsWindow.show(); return }
        arranging = false
        if item == nil {
            // First use: put the divider left of everything that shows now.
            await place(keep: Model.shared.look().items.filter { $0.isDrawn && !$0.isSystem }.count)
            Prefs.d.set(true, forKey: "hide")
        }
        guard !busy, item != nil else { return }
        busy = true
        for _ in 0..<2 {
            let bar = Model.shared.look()
            // One app's items are told apart by their order, which the drop changed. It is the one by our button.
            let near = button()?.midX ?? 0
            guard let area = Model.shared.area, let from = bar.items.dropFirst(bar.behind ?? 0)
                .filter({ $0.isDrawn && ($0.id == i.id || ($0.appPID != nil && $0.appPID == i.appPID)) })
                .map(\.frame).min(by: { abs($0.midX - near) < abs($1.midX - near) }) else { break }
            // Dropped on the far side of the notch, it goes to the left end, behind the «.
            await drag(from: CGPoint(x: from.midX, y: from.midY), to: CGPoint(x: area.notch.minX - 100, y: from.midY))
            if let kept = await landed(), kept < bar.kept { hides += 1; break }
        }
        busy = false
        await Model.shared.refresh(full: true)
        Prefs.d.set(Model.shared.kept, forKey: "keep")
    }

    /// Puts a hidden item back in the bar where it was dropped: shows it left of the notch, and drags it over.
    func show(_ i: MenuItem, at x: CGFloat? = nil) async {
        guard Permissions.canPress else { SettingsWindow.show(); return }
        guard !busy else { return }
        busy = true; arranging = false
        let model = Model.shared
        try? await Task.sleep(for: .milliseconds(180))   // until the view it came from is gone
        for _ in 0..<2 {
            let before = model.look().items.map(\.name)
            await model.open(forPicture: false)
            let bar = model.bar
            guard bar.isOpen, let area = model.area, let from = bar.items.first(where: { $0.id == i.id && $0.isDrawn })?.frame, let button = button() else { break }
            // Left of the first icon that shows, a full bar would push it straight back out.
            let first = bar.items.dropFirst(bar.behind ?? 0).first { $0.isDrawn && !$0.isSystem && $0.frame.midX > area.notch.maxX }?.frame.maxX ?? button.minX
            await drag(from: CGPoint(x: from.midX, y: from.midY), to: CGPoint(x: min(max(x ?? 0, first + 2), max(first + 2, button.midX)), y: from.midY))
            try? await Task.sleep(for: .milliseconds(300))
            model.close()
            if item == nil { try? await Task.sleep(for: .milliseconds(700)) } else { _ = await landed() }
            // Try again only if nothing moved: one app's items are told apart by their order.
            if model.look().items.map(\.name) != before { shows += 1; break }
        }
        model.close()
        busy = false
        await model.refresh(full: true)
        if item != nil { Prefs.d.set(model.kept, forKey: "keep") }
    }

    private func drag(from: CGPoint, to: CGPoint) async {
        let source = CGEventSource(stateID: .hidSystemState)
        let home = CGEvent(source: nil)?.location ?? from
        func post(_ t: CGEventType, _ p: CGPoint, _ flags: CGEventFlags = .maskCommand) async {
            let e = CGEvent(mouseEventSource: source, mouseType: t, mouseCursorPosition: p, mouseButton: .left)
            e?.flags = flags; e?.setIntegerValueField(.mouseEventClickState, value: t == .mouseMoved ? 0 : 1)
            e?.post(tap: .cghidEventTap)
            try? await Task.sleep(for: .milliseconds(16))
        }
        await post(.mouseMoved, from); try? await Task.sleep(for: .milliseconds(50))
        await post(.leftMouseDown, from); try? await Task.sleep(for: .milliseconds(70))
        for n in 1...12 { await post(.leftMouseDragged, CGPoint(x: from.x + (to.x - from.x) * CGFloat(n) / 12, y: from.y)) }
        try? await Task.sleep(for: .milliseconds(100))
        await post(.leftMouseUp, to)
        await post(.mouseMoved, home, [])
    }
}

/// Watches for a menu bar item being ⌘-dragged onto the Undernotch button.
@MainActor final class DropWatch {
    private var dragged: MenuItem?
    var isDragging: Bool { dragged != nil }
    /// Where the button was when the drag began: macOS moves it aside to make room.
    private var target = CGRect.zero
    private(set) var over = false { didSet { if over != oldValue { changed(over) } } }
    var changed: (Bool) -> Void = { _ in }

    /// The button, or the view that is open.
    private func isTarget(_ p: CGPoint) -> Bool { target.contains(p) || Panels.shared.contains(Coordinates.flip(p)) }

    func handle(_ e: NSEvent) {
        let at = Coordinates.flip(NSEvent.mouseLocation)
        switch e.type {
        case .flagsChanged: if e.modifierFlags.contains(.command) { Model.shared.look() }   // fresh for a drag
        case .leftMouseDown:
            dragged = nil
            guard e.modifierFlags.contains(.command), !Tidy.shared.busy, let b = Tidy.shared.button() else { return }
            guard let area = Model.shared.area, area.screen.contains(at), at.y < area.notch.maxY else { return }
            dragged = Model.shared.bar.items.first { $0.isDrawn && $0.isMovable && $0.frame.contains(at) }
            target = b
        case .leftMouseDragged: if dragged != nil { over = isTarget(at) }
        case .leftMouseUp:
            guard let item = dragged else { return }
            dragged = nil
            let hit = isTarget(at); over = false; Panels.shared.closeAll()
            guard hit else { return }
            Task { try? await Task.sleep(for: .milliseconds(450)); await Tidy.shared.hide(item) }
        default: break
        }
    }
}
