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
    var ownFrame: () -> CGRect? = { nil }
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

    /// Cheap enough for a timer: windows only unless a surface is opening.
    func refresh(full: Bool) async {
        guard !busy else { return }
        busy = true; defer { busy = false }
        area = NotchArea.current
        canPress = Permissions.canPress; canCapture = Permissions.canCapture
        guard let area else { items = []; hidden = []; return }
        let own = [ownFrame()].compactMap { $0 }
        let known = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var next: [MenuItem] = await Task.detached {
            let extras = full ? Scanner.extras().map(\.info) : []
            return Layout.items(windows: Scanner.windows(), extras: extras, in: area, excluding: own).map { i in
                guard i.name == nil, let k = known[i.id] else { return i }
                var i = i; i.name = k.name; i.appPID = k.appPID; return i
            }
        }.value
        if let only { next = next.filter { $0.isSystem || $0.name.map(only.contains) == true } }
        if next != items { items = next; hidden = Layout.hidden(next) }
        if full {
            let fresh = await Capture.icons(next)
            icons.merge(fresh) { _, n in n }
            let live = Set(next.map(\.id)); icons = icons.filter { live.contains($0.key) }
        }
    }

    func press(_ i: MenuItem, right: Bool = false) {
        Panels.shared.closeAll()
        guard canPress else { SettingsWindow.show(); return }
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.06) { Presser.press(i, right: right) }
    }
}

enum Prefs {
    static let d = UserDefaults.standard
    static func register() {
        d.register(defaults: ["button": Surface.shelf.rawValue, "hover": Surface.notch.rawValue, "scroll": true, "hotkey": true, "showCount": true])
    }
    static var button: Surface { Surface(rawValue: d.string(forKey: "button") ?? "") ?? .shelf }
    static var hover: Surface? { Surface(rawValue: d.string(forKey: "hover") ?? "") }
    static var names: [SavedName] {
        get { d.data(forKey: "names").flatMap { try? JSONDecoder().decode([SavedName].self, from: $0) } ?? [] }
        set { d.set(try? JSONEncoder().encode(newValue), forKey: "names") }
    }
}
