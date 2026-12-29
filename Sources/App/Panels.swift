import AppKit
import Combine
import SwiftUI

final class Panel: NSPanel {
    var takesKeys = false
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
    var pinned = false

    /// Opened by a click or a key, a view stays until the user is done with it.
    /// Opened by the pointer alone, it goes when the pointer leaves.
    private var byPointer = false

    func toggle(_ s: Surface) { open == s ? closeAll() : show(s) }

    func show(_ s: Surface) { show(s, byPointer: false) }

    func show(_ s: Surface, byPointer: Bool) {
        guard !opening else { return }
        opening = true
        Task {
            closeAll()
            await Model.shared.refresh()
            guard let area = Model.shared.area else { opening = false; SettingsWindow.show(); return }
            self.byPointer = byPointer
            present(s, area)
            opening = false
            await Model.shared.updateIcons()
        }
    }

    private func present(_ s: Surface, _ area: NotchArea) {
        let p = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = s != .strip
        p.level = NSWindow.Level(Int(CGWindowLevelForKey(.popUpMenuWindow)))
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.isReleasedWhenClosed = false; p.takesKeys = s == .finder
        p.setAccessibilityTitle("Undernotch \(s.title)")
        let model = Model.shared
        let view: AnyView
        switch s {
        case .shelf: view = AnyView(ShelfView())
        case .notch: view = AnyView(NotchView(notchHeight: area.notch.height))
        case .strip: StripScroll.shared.reset(); view = AnyView(StripView(size: model.strip!.size))
        case .finder: view = AnyView(FinderView())
        }
        let host = NSHostingView(rootView: view)
        p.contentView = host
        host.sizingOptions = .intrinsicContentSize   // or the window would grow to one side only
        place(p, s, area)
        s == .finder ? p.makeKeyAndOrderFront(nil) : p.orderFrontRegardless()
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
        guard byPointer else { return }
        if panel.frame.insetBy(dx: -24, dy: -24).contains(NSEvent.mouseLocation) { leftAt = nil; return }
        let since = leftAt ?? Date(); leftAt = since
        if Date().timeIntervalSince(since) > (open == .notch ? 0.5 : 2.5) { closeAll() }
    }

    func closeAll() { timer?.invalidate(); timer = nil; resize = nil; panel?.orderOut(nil); panel = nil; open = nil }

    func contains(_ p: NSPoint) -> Bool { panel?.frame.contains(p) ?? false }
}
