import AppKit
import SwiftUI

enum Surface: String, CaseIterable, Identifiable {
    case shelf, strip, notch, finder
    var id: String { rawValue }
    var title: String {
        switch self {
        case .shelf: "Shelf"
        case .strip: "Scrolling strip"
        case .notch: "Notch panel"
        case .finder: "Finder"
        }
    }
}

@MainActor final class Model: ObservableObject {
    static let shared = Model()
    @Published var items: [MenuItem] = []
    @Published var hidden: [MenuItem] = []
    @Published var icons: [CGWindowID: Icon] = [:]
    @Published var canPress = Permissions.canPress
    @Published var canCapture = Permissions.canCapture
    @Published var names: [SavedName] = Prefs.names { didSet { Prefs.names = names } }
    private(set) var area: NotchArea?
    var ownFrames: () -> [CGRect] = { [] }
    /// Items right of the divider.
    @Published private(set) var kept = 0
    /// For store pictures: leaves out items that are not from tools/demo-items.
    var only: Set<String>?
    private var busy = false

    var strip: CGRect? { area.map { Layout.stripFrame(items, in: $0) } }

    func name(_ i: MenuItem) -> String {
        if let p = icons[i.id]?.print, let n = Names.lookup(p, in: names) { return n }
        if let n = i.name { return n }
        return "Item \((items.firstIndex { $0.id == i.id } ?? 0) + 1)"
    }

    func rename(_ i: MenuItem, to name: String) {
        guard let p = icons[i.id]?.print else { return }
        names = Names.set(name, for: p, in: names)
    }

    /// With a second display, the space left of this one may be its menu bar.
    private var pushed: CGFloat { NSScreen.screens.count == 1 ? 2000 : 0 }

    /// The items as they are at this moment, without waiting for a refresh.
    func look() -> [MenuItem] {
        guard let area else { return [] }
        return Layout.items(windows: Scanner.windows(), extras: [], in: area, excluding: ownFrames(), pushed: pushed)
    }

    /// Items whose app has been asked for a name. Asking every app takes about
    /// half a second, so it happens once for each new item.
    private var asked: Set<CGWindowID> = []

    /// Cheap enough for a timer. `quick` never waits for other apps, for when
    /// a view is about to open; `full` also takes new pictures.
    func refresh(full: Bool, quick: Bool = false) async {
        guard quick || !busy else { return }
        if !quick { busy = true }
        defer { if !quick { busy = false } }
        area = NotchArea.current
        canPress = Permissions.canPress; canCapture = Permissions.canCapture
        guard let area else { items = []; hidden = []; return }
        let own = ownFrames(), pushed = pushed
        let known = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }), asked = asked
        var (next, answered): ([MenuItem], Bool) = await Task.detached {
            func items(_ w: [StatusWindow], _ e: [ExtraInfo]) -> [MenuItem] {
                Layout.items(windows: w, extras: e, in: area, excluding: own, pushed: pushed).map { i in
                    guard let k = known[i.id], k.name != nil else { return i }
                    var i = i; i.name = k.name; i.appPID = k.appPID; return i
                }
            }
            let plain = items(Scanner.windows(), [])
            guard !quick, plain.contains(where: { $0.name == nil && !asked.contains($0.id) }) else { return (plain, false) }
            let (windows, extras) = Scanner.look()
            return (items(windows, extras), !extras.isEmpty)   // empty: the bar would not hold still
        }.value
        if answered { self.asked = Set(next.map(\.id)) }
        if let only { next = next.filter { $0.isSystem || $0.name.map(only.contains) == true } }
        let divider = Tidy.shared.frame
        if next != items { items = next }
        // The bar shifts while a view is open; what it lists should not.
        let parked = Set(hidden.map(\.id)), eased = Tidy.shared.isEased
        let gone = eased ? next.filter { parked.contains($0.id) } : Layout.hidden(next, divider: divider)
        if gone != hidden { hidden = gone }
        if let divider, !eased { let k = Layout.kept(next, divider: divider); if k != kept { kept = k } }
        // Nothing drawn means the bar is away, and its layout cannot be trusted.
        if next.contains(where: \.isDrawn) { Tidy.shared.fit(); Tidy.shared.check() }
        if full { await updateIcons() }
    }

    func updateIcons() async {
        let fresh = await Capture.icons(items)
        icons.merge(fresh) { _, n in n }
        let live = Set(items.map(\.id)); icons = icons.filter { live.contains($0.key) }
    }

    func press(_ i: MenuItem, right: Bool = false) {
        Panels.shared.closeAll()
        guard canPress else { SettingsWindow.show(); return }
        Task {
            let i = await Tidy.shared.bring(i, drawn: right)
            DispatchQueue.global(qos: .userInitiated).async { Presser.press(i, right: right) }
        }
    }
}

enum Prefs {
    static let d = UserDefaults.standard
    static func register() {
        d.register(defaults: ["button": Surface.shelf.rawValue, "hover": Surface.notch.rawValue, "scroll": true, "hotkey": true, "showCount": true, "hide": false, "keep": 4])
    }
    static var button: Surface { Surface(rawValue: d.string(forKey: "button") ?? "") ?? .shelf }
    static var hover: Surface? { Surface(rawValue: d.string(forKey: "hover") ?? "") }
    static var names: [SavedName] {
        get { d.data(forKey: "names").flatMap { try? JSONDecoder().decode([SavedName].self, from: $0) } ?? [] }
        set { d.set(try? JSONEncoder().encode(newValue), forKey: "names") }
    }
}
