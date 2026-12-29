import AppKit
import SwiftUI

/// An icon being dragged out of a view. Dropped on the menu bar right of the notch, it goes back there.
@MainActor final class Carry: ObservableObject {
    static let shared = Carry()
    @Published private(set) var item: MenuItem?
    @Published private(set) var overBar = false
    private var ghost: NSPanel?

    func move(_ i: MenuItem) {
        if item == nil {
            guard ghost == nil, !Tidy.shared.busy else { return }
            item = i
            let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false; p.ignoresMouseEvents = true; p.isReleasedWhenClosed = false
            p.level = NSWindow.Level(Int(CGWindowLevelForKey(.popUpMenuWindow)) + 1)
            p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
            let host = NSHostingView(rootView: Ghost(item: i)); p.contentView = host
            p.setContentSize(host.fittingSize); ghost = p
        }
        guard item?.id == i.id, let p = ghost else { return }
        let at = NSEvent.mouseLocation
        overBar = isOverBar(at)
        p.setFrameOrigin(NSPoint(x: at.x - p.frame.width / 2, y: at.y - p.frame.height / 2))
        p.orderFrontRegardless()
    }

    func drop() {
        guard let i = item else { return }
        let at = NSEvent.mouseLocation, hit = isOverBar(at)
        cancel()
        guard hit else { return }
        Panels.shared.closeAll()
        Task { await Tidy.shared.show(i, at: at.x) }
    }

    func cancel() { ghost?.orderOut(nil); ghost = nil; item = nil; overBar = false }

    private func isOverBar(_ p: NSPoint) -> Bool {
        guard let area = Model.shared.area, !Panels.shared.contains(p) else { return false }
        return Layout.isBar(Coordinates.flip(p), in: area)
    }
}

private struct Ghost: View {
    @ObservedObject var carry = Carry.shared
    let item: MenuItem
    var body: some View {
        ItemIcon(item: item).frame(minWidth: 26).padding(.horizontal, 6).frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 8).fill(Look.panel))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(carry.overBar ? Look.accent : .white.opacity(0.16), lineWidth: carry.overBar ? 2 : 1))
            .foregroundStyle(.white).environment(\.colorScheme, .dark)
    }
}
