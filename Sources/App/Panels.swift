import AppKit
import Combine
import SwiftUI

final class Panel: NSPanel {
    var takesKeys = false
    /// Sees each key first; true when it was one of ours.
    var key: (NSEvent) -> Bool = { _ in false }
    override func sendEvent(_ e: NSEvent) { if e.type == .keyDown, key(e) { return }; super.sendEvent(e) }
    override var canBecomeKey: Bool { takesKeys }
    // The notch panel and the strip sit on the menu bar, where AppKit would push them down.
    override func constrainFrameRect(_ r: NSRect, to s: NSScreen?) -> NSRect { r }
}

@MainActor final class Panels {
    static let shared = Panels()
    private(set) var open: Surface?
    private var panel: Panel?
    private var timer: Timer?
    private var leftAt: Date?
    private var opening = false
    private var resize: AnyCancellable?
    private var stage = Stage()
    var pinned = false

    /// Opened by a click or a key, a view stays until the user is done with it.
    /// Opened by the pointer alone, it goes when the pointer leaves.
    private var byPointer = false

    func toggle(_ s: Surface, byKey: Bool = false) { open == s ? closeAll() : show(s, byKey: byKey) }

    func show(_ s: Surface) { show(s, byPointer: false) }

    func show(_ s: Surface, byPointer: Bool = false, byKey: Bool = false) {
        guard !opening else { return }
        opening = true
        Task {
            closeAll()
            await Model.shared.refresh()
            guard let area = Model.shared.area else { opening = false; SettingsWindow.show(); return }
            self.byPointer = byPointer
            present(s, area)
            if byKey, s == .shelf || s == .notch, !Model.shared.hidden.isEmpty { stage.pick = 0 }
            opening = false
            await Model.shared.updateIcons()
        }
    }

    private func present(_ s: Surface, _ area: NotchArea) {
        let p = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = s != .strip
        p.level = NSWindow.Level(Int(CGWindowLevelForKey(.popUpMenuWindow)))
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.isReleasedWhenClosed = false
        // One opened by pointing leaves the keyboard with the app in use.
        p.takesKeys = !byPointer
        p.key = { [weak self] in self?.key($0) ?? false }
        p.setAccessibilityTitle("Undernotch \(s.title)")
        let model = Model.shared
        let view: AnyView
        stage = Stage()
        switch s {
        case .shelf: view = AnyView(ShelfView(stage: stage))
        case .notch: view = AnyView(NotchView(stage: stage, notch: area.notch.size))
        case .strip: StripScroll.shared.reset(); view = AnyView(StripView(stage: stage, size: model.strip!.size))
        case .finder: view = AnyView(FinderView(stage: stage))
        }
        let host = NSHostingView(rootView: view)
        p.contentView = host
        host.sizingOptions = .intrinsicContentSize   // or the window would grow to one side only
        place(p, s, area)
        if s == .shelf, let middle = byPointer ? area.notch.midX : Tidy.shared.button()?.midX, p.frame.width > 0 {
            stage.from = UnitPoint(x: min(max(0, (middle - p.frame.minX) / p.frame.width), 1), y: 0)
        }
        if Self.still { stage.shown = true }
        p.takesKeys ? p.makeKeyAndOrderFront(nil) : p.orderFrontRegardless()
        if !stage.shown {
            // The first layout has to be over, or it would be animated as well.
            host.layoutSubtreeIfNeeded()
            let stage = stage
            DispatchQueue.main.async { [weak self] in
                guard self?.panel === p else { return }
                withAnimation(s == .notch ? .spring(duration: 0.28, bounce: 0.12) : .easeOut(duration: 0.16)) { stage.shown = true }
                self?.followShadow(p, for: 0.34)
            }
        }
        panel = p; open = s; leftAt = nil
        // New icons and pictures change the size while a view is open.
        resize = Model.shared.objectWillChange.debounce(for: .milliseconds(20), scheduler: RunLoop.main).sink { [weak self] _ in
            guard let self, let p = self.panel, s != .strip else { return }
            self.place(p, s, area)
        }
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { _ in MainActor.assumeIsolated { Panels.shared.tick() } }
    }

    private func place(_ p: Panel, _ s: Surface, _ area: NotchArea) {
        guard let size = p.contentView?.fittingSize else { return }
        let model = Model.shared
        let bottom = area.notch.maxY + 6
        var f: CGRect
        switch s {
        case .shelf:
            // Under what opened it: the notch, or our button.
            let middle = byPointer ? area.notch.midX : Tidy.shared.button()?.midX ?? area.notch.midX
            f = CGRect(x: middle - size.width / 2, y: bottom, width: size.width, height: size.height)
        case .notch: f = CGRect(x: area.notch.midX - size.width / 2, y: area.screen.minY, width: size.width, height: size.height)
        case .strip: f = model.strip!
        case .finder: f = CGRect(x: area.notch.midX - size.width / 2, y: bottom + 50, width: size.width, height: size.height)
        }
        f.origin.x = min(max(f.minX, area.screen.minX + 8), area.screen.maxX - f.width - (s == .strip ? 0 : 8))
        let r = Coordinates.flip(f)
        if p.frame != r { p.setFrame(r, display: true) }
    }

    /// Surfaces close by themselves once the pointer has been away for a while.
    private func tick() {
        guard let panel, let open, !pinned else { return }
        if open == .finder { if !panel.isKeyWindow { closeAll() }; return }
        guard byPointer, Carry.shared.item == nil else { leftAt = nil; return }
        if panel.frame.insetBy(dx: -24, dy: -24).contains(NSEvent.mouseLocation) { leftAt = nil; return }
        let since = leftAt ?? Date(); leftAt = since
        if Date().timeIntervalSince(since) > (open == .notch ? 0.5 : 2.5) { closeAll() }
    }

    /// For Reduce Motion, and pictures.
    private static var still: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// The shadow is drawn from the window's outline, which macOS does not look at again by itself.
    private func followShadow(_ p: Panel, for time: TimeInterval) {
        guard p.hasShadow else { return }
        let end = Date().addingTimeInterval(time)
        Task { while Date() < end, p.isVisible { p.invalidateShadow(); try? await Task.sleep(for: .milliseconds(16)) }; p.invalidateShadow() }
    }

    /// Closed as far as anyone else can tell at once; the picture of it takes a moment longer to go.
    func closeAll() {
        timer?.invalidate(); timer = nil; resize = nil
        Carry.shared.cancel()
        guard let p = panel else { return }
        panel = nil; open = nil
        guard !Self.still else { p.orderOut(nil); return }
        p.ignoresMouseEvents = true   // a click meant for the bar must not land on it
        if p.isKeyWindow { p.takesKeys = false; p.resignKey() }
        withAnimation(.easeIn(duration: 0.12)) { stage.shown = false }
        followShadow(p, for: 0.13)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { p.orderOut(nil) }
    }

    /// Esc closes, arrows choose, Return and Space open. The finder has its own keys.
    private func key(_ e: NSEvent) -> Bool {
        guard let open, open != .finder, e.modifierFlags.isDisjoint(with: [.command, .control, .option]) else { return false }
        if e.keyCode == 53 { closeAll(); return true }
        let hidden = Model.shared.hidden
        if e.keyCode == 36 || e.keyCode == 76 || e.keyCode == 49 {
            if open != .strip, let n = stage.pick, hidden.indices.contains(n) { Model.shared.press(hidden[n]) }
            return true
        }
        guard let arrow = [123: Arrow.left, 124: .right, 125: .down, 126: .up][Int(e.keyCode)] else { return false }
        switch open {
        case .strip: if arrow == .left || arrow == .right { withAnimation(.easeOut(duration: 0.18)) { StripScroll.shared.move(arrow == .left ? -120 : 120) } }
        case .shelf: stage.pick = Layout.step(stage.pick, arrow, rows: ShelfView.rows.map(\.count))
        default: stage.pick = Layout.step(stage.pick, arrow, rows: Layout.rows(hidden, width: CGFloat(NotchView.columns)) { _ in 1 }.map(\.count))
        }
        return true
    }

    var hasKeys: Bool { panel?.isKeyWindow ?? false }
    func contains(_ p: NSPoint) -> Bool { panel?.frame.contains(p) ?? false }
}
