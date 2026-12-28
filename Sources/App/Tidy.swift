import AppKit

/// An invisible status item that hides everything to its left. Stretched wider
/// than the room beside the notch, it pushes those items to where macOS stops
/// drawing them, and every view finds them like items that did not fit.
@MainActor final class Tidy: ObservableObject {
    static let shared = Tidy()
    /// While arranging, the divider is a visible bar and nothing is pushed away.
    @Published var arranging = false { didSet { if arranging != oldValue { fit() } } }
    @Published private(set) var busy = false
    private var item: NSStatusItem?
    private var length = Layout.dividerLength
    /// The divider's length while a view or a menu is open.
    private var eased: CGFloat?
    var isEased: Bool { eased != nil && !busy }
    private var easedAt = Date.distantPast
    private var pressing = false
    private var before: Set<CGWindowID> = []
    /// The Undernotch button must stay to the right, or it would hide itself.
    var button: () -> CGRect? = { nil }

    var frame: CGRect? { item?.button?.window.map { Coordinates.flip($0.frame) } }

    private var name: String { "Divider\(Prefs.d.integer(forKey: "dividerNumber"))" }
    private func key(_ name: String) -> String { "NSStatusItem Preferred Position \(name)" }

    func start() {
        guard Prefs.d.bool(forKey: "hide") else { return }
        if Prefs.d.object(forKey: key(name)) == nil { Task { await place(keep: Prefs.d.integer(forKey: "keep")) } } else { make() }
    }

    /// Follows the switch in Settings.
    func update() async {
        let on = Prefs.d.bool(forKey: "hide")
        guard on != (item != nil), !busy else { return }
        if on { await place(keep: Prefs.d.integer(forKey: "keep")) } else {
            arranging = false; remove()
            await settle()
        }
    }

    private func make() {
        let s = NSStatusBar.system.statusItem(withLength: Layout.dividerLength)
        s.autosaveName = name
        s.button?.setAccessibilityLabel("Undernotch divider")
        item = s; length = Layout.dividerLength
        fit()   // macOS sorts the item into its saved place when its length changes
    }

    private func remove() { if let item { NSStatusBar.system.removeStatusItem(item) }; item = nil }

    private func settle() async {
        try? await Task.sleep(for: .milliseconds(400))
        await Model.shared.refresh(full: false, quick: true)
        Task { await Model.shared.refresh(full: true) }
    }

    /// Moves the divider so that `keep` items stay to its right. macOS sorts
    /// by saved positions that other apps keep private, so this tries one,
    /// looks where the divider landed, and narrows the range.
    func place(keep: Int) async {
        guard !busy else { return }
        busy = true; defer { busy = false }
        let keep = min(keep, Model.shared.look().filter { !$0.isSystem }.count)
        for _ in 0..<2 {
            await search(keep: keep)
            await settle()
            // An app that opened or quit meanwhile would have spoiled the count.
            if let f = frame, Layout.kept(Model.shared.look(), divider: f) == keep { break }
        }
    }

    private func search(keep: Int) async {
        var low = 0.0, high = 4000.0
        let items = Model.shared.look()
        var guess = Layout.position(items, keep: keep)
        // After a ⌘-drag macOS has the parked items' positions as they were then,
        // far to the left, so the second try is where the item is right now.
        var parked = Model.shared.area.flatMap { Layout.parked(items, keep: keep, in: $0) }
        var best: (off: Int, at: Double)?
        for _ in 0..<14 {
            guard let kept = await attempt(guess) else { break }
            let off = abs(kept - keep);
            if kept >= 0, best.map({ off < $0.off }) ?? true { best = (off, guess) }
            if off == 0 { break }
            if kept < keep { low = guess } else { high = guess }
            if high - low < 1 { break }
            if kept > keep, low == 0 { guess = max(1, guess - 42 * Double(kept - keep)) }
            else if kept < keep, high == 4000 { guess = parked.flatMap { $0 > low + 1 ? $0 : nil } ?? min(guess * 1.4, 3999); parked = nil }
            else { guess = (low + high) / 2 }
        }
        if let best, best.off > 0 { _ = await attempt(best.at) }
    }

    /// How many items are right of a divider put at this position, or -1 when
    /// it would hide our own button.
    private func attempt(_ position: Double) async -> Int? {
        remove()
        // Removing an item erases its saved place, so each try gets a new name.
        Prefs.d.set(Prefs.d.integer(forKey: "dividerNumber") + 1, forKey: "dividerNumber")
        Prefs.d.set(position, forKey: key(name))
        make()
        // macOS pauses for up to half a second in the middle of moving it.
        var last: CGRect?, same = 0
        for _ in 0..<40 {
            try? await Task.sleep(for: .milliseconds(60))
            guard let f = frame, f.width > length else { continue }
            same = f == last ? same + 1 : 0; last = f
            guard same >= 10 else { continue }
            if let b = button(), b.midX < f.midX { return -1 }
            return Layout.kept(Model.shared.look(), divider: f)
        }
        return nil
    }

    /// Changing the length makes macOS sort again, so it only happens when needed.
    func fit() {
        guard let item else { return }
        item.button?.title = arranging ? "|" : ""
        var want = Layout.dividerLength
        if !arranging, let eased { want = eased } else if !arranging, let area = Model.shared.area {
            want = Layout.stretch(Model.shared.items, in: area)
            if length >= want - 20, length <= want + 60 { return }
        }
        if want != length { length = want; item.length = want }
    }

    /// Brings the hidden items up against the notch, since a menu opens where its
    /// item is. Called as a view opens; they go back once it and any menu close.
    func ease() {
        guard item != nil, !busy, !arranging, eased == nil, let area = Model.shared.area, let f = frame else { return }
        let first = Model.shared.hidden.map(\.frame.minX).min() ?? f.minX
        eased = Layout.eased(divider: f, first: first, in: area); easedAt = Date()
        fit()
        Task {
            var quiet = 0
            while quiet < 2 {
                try? await Task.sleep(for: .milliseconds(400))
                quiet = Panels.shared.open != nil || pressing || Scanner.dropdowns().contains { !before.contains($0) } ? 0 : quiet + 1
            }
            eased = nil; fit()
        }
    }

    /// Makes sure a hidden item is by the notch and gives back its place.
    /// `drawn` asks for it to be visible, which a right-click needs.
    func bring(_ i: MenuItem, drawn: Bool) async -> MenuItem {
        before = Scanner.dropdowns()
        guard var now = Scanner.now(i) else { return i }
        guard let area = Model.shared.area, let d = frame, now.frame.midX < d.midX, !busy else { return now }
        pressing = true
        let parked = eased == nil
        ease()
        // A view has usually been open long enough for the move to be over.
        if easedAt.timeIntervalSinceNow > -0.8 { now = await settled(now, moving: parked && eased != nil) }
        if drawn, !now.isDrawn, let e = eased, e > Layout.dividerLength {
            eased = max(Layout.dividerLength, e - (area.notch.maxX + 12 - now.frame.minX)); fit()
            now = await settled(now, moving: eased != e)
        }
        Task { try? await Task.sleep(for: .seconds(1.5)); pressing = false }
        return now
    }

    /// Waits for macOS to move the item, which can take a moment to begin, and
    /// then to finish. `moving` is false when it may be in place already.
    private func settled(_ i: MenuItem, moving: Bool) async -> MenuItem {
        var last = i, same = 0, moved = !moving
        for _ in 0..<45 {
            try? await Task.sleep(for: .milliseconds(30))
            guard let n = Scanner.now(i) else { break }
            if n.frame != last.frame { moved = true; same = 0 } else { same += 1 }
            last = n
            if same >= 5, moved { break }
        }
        return last
    }

    /// Moves an item behind the divider the way a person would, with a ⌘-drag.
    /// macOS offers no other way to move another app's item.
    func hide(_ i: MenuItem) async {
        guard Permissions.canPress else { SettingsWindow.show(); return }
        arranging = false
        if item == nil {
            // First use: put the divider left of everything that shows now.
            await place(keep: Model.shared.look().filter { $0.isDrawn && !$0.isSystem }.count)
            Prefs.d.set(true, forKey: "hide")
        }
        guard !busy else { return }
        busy = true
        for _ in 0..<2 {
            guard let i = Scanner.now(i), i.isDrawn, let d = frame, i.frame.midX > d.midX else { break }
            await drag(from: CGPoint(x: i.frame.midX, y: i.frame.midY), to: CGPoint(x: d.minX + d.width / 5, y: i.frame.midY))
            try? await Task.sleep(for: .milliseconds(500))
        }
        busy = false
        await settle()
        if let f = frame { Prefs.d.set(Layout.kept(Model.shared.look(), divider: f), forKey: "keep") }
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
    /// Where the button was when the drag began: macOS moves it aside to make room.
    private var target = CGRect.zero
    private(set) var over = false { didSet { if over != oldValue { changed(over) } } }
    var changed: (Bool) -> Void = { _ in }

    func handle(_ e: NSEvent) {
        let at = Coordinates.flip(NSEvent.mouseLocation)
        switch e.type {
        case .leftMouseDown:
            dragged = nil
            guard e.modifierFlags.contains(.command), !Tidy.shared.busy, let b = Tidy.shared.button() else { return }
            guard let area = Model.shared.area, area.screen.contains(at), at.y < area.notch.maxY else { return }
            // Looked up now, since the last regular look may be seconds old.
            dragged = Model.shared.look().first { $0.isDrawn && $0.isMovable && $0.frame.contains(at) }
            target = b
        case .leftMouseDragged: if dragged != nil { over = target.contains(at) }
        case .leftMouseUp:
            guard let item = dragged else { return }
            dragged = nil
            let hit = target.contains(at); over = false
            guard hit else { return }
            Task { try? await Task.sleep(for: .milliseconds(450)); await Tidy.shared.hide(item) }
        default: break
        }
    }
}
