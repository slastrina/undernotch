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
    @Published var icons: [String: NSImage] = [:]
    @Published var canPress = Permissions.canPress
    @Published var canCapture = Permissions.canCapture
    @Published var names: [String: String] = Prefs.names { didSet { Prefs.names = names } }
    private(set) var area: NotchArea?
    private(set) var bar = Bar()
    /// Items right of the divider.
    @Published private(set) var kept = 0
    /// For pictures: only the items of tools/demo-items, all as if hidden.
    var demoOnly = false
    private var busy = false
    let drops = DropWatch()

    var strip: CGRect? { area.map { Layout.stripFrame(items, in: $0) } }

    func name(_ i: MenuItem) -> String { names[i.key] ?? i.name }

    func rename(_ i: MenuItem, to name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        names[i.key] = n.isEmpty ? nil : n
    }

    /// When the bar last changed. Icons go on sliding for some 0.6 s after macOS lists them in their new places.
    private var moved = Date.distantPast

    /// The bar as it is at this moment.
    @discardableResult func look() -> Bar {
        // During a ⌘-drag macOS lists nothing but the item being dragged.
        if NSEvent.pressedMouseButtons & 1 != 0, CGEventSource.flagsState(.combinedSessionState).contains(.maskCommand) || drops.isDragging { return bar }
        area = NotchArea.current
        let was = bar
        bar = area.flatMap { Scanner.read($0, divider: Tidy.shared.frame) } ?? Bar()
        if bar.isOpen != was.isOpen || bar.items.map(\.frame) != was.items.map(\.frame) { moved = Date() }
        return bar
    }

    /// Cheap enough for a timer. `full` also takes new pictures.
    func refresh(full: Bool = false) async {
        canPress = Permissions.canPress; canCapture = Permissions.canCapture
        look()
        guard let area else { items = []; hidden = []; return }
        let show = { (i: MenuItem) in !self.demoOnly || i.isSystem || i.key.hasPrefix("demo#") }
        let next = bar.items.filter(show), gone = demoOnly ? next.filter { !$0.isSystem } : bar.hidden(in: area)
        if next != items { items = next }
        if gone != hidden { hidden = gone }
        if bar.behind != nil, bar.kept != kept { kept = bar.kept }
        let live = Set(next.map(\.id))
        if icons.keys.contains(where: { !live.contains($0) }) { icons = icons.filter { live.contains($0.key) } }
        Tidy.shared.fit()
        if full || bar.isOpen { await updateIcons() }
    }

    /// False when the pictures could not be taken now.
    @discardableResult func updateIcons() async -> Bool {
        guard let area, !busy else { return false }
        busy = true; defer { busy = false }
        look()
        // A picture of sliding icons would cut them in half.
        for _ in 0..<20 where moved.timeIntervalSinceNow > -0.6 { try? await Task.sleep(for: .milliseconds(100)); look() }
        guard moved.timeIntervalSinceNow <= -0.6 else { return false }
        let before = look().items, fresh = await Capture.icons(before, in: area)
        // Icons that moved meanwhile would get each other's pictures.
        guard look().items.map(\.frame) == before.map(\.frame), !fresh.isEmpty else { return false }
        icons.merge(fresh) { _, n in n }
        return true
    }

    /// How often each item's picture was asked for in vain.
    private var tried: [String: Int] = [:]
    private var learning = false

    /// A hidden icon is drawn nowhere, so its picture has to come from a moment
    /// when it shows. Opens the bar's « for half a second, once for each new icon.
    func learn() async {
        let new = hidden.filter { icons[$0.id] == nil && tried[$0.id, default: 0] < 3 }.map(\.id)
        guard !new.isEmpty, Panels.shared.open == nil || tried.isEmpty, await takePictures() else { return }
        for id in new where icons[id] == nil { tried[id, default: 0] += 1 }
    }

    /// When every hidden icon's picture was last taken.
    private var pictured = Date.distantPast

    /// Opens the « for as long as it takes. False when this is no moment for it.
    @discardableResult func takePictures() async -> Bool {
        guard !learning, canCapture, bar.more != nil, !bar.isOpen, !Tidy.shared.busy, !Tidy.shared.arranging else { return false }
        learning = true; defer { learning = false }
        pictured = Date()
        await open()
        for _ in 0..<12 {
            if bar.isOpen, await updateIcons() { break }
            try? await Task.sleep(for: .milliseconds(120))
        }
        close()
        return true
    }

    /// Hidden icons change too: a battery, a count. New pictures are taken while nobody is using the Mac.
    func freshen() async {
        guard Prefs.d.bool(forKey: "freshen"), !hidden.isEmpty, Panels.shared.open == nil else { return }
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        guard Pictures.isQuiet(idle: idle, age: -pictured.timeIntervalSinceNow), CGDisplayIsAsleep(CGMainDisplayID()) == 0 else { return }
        await takePictures()
    }

    /// Shows the hidden icons left of the notch, and waits until they stand still.
    func open(forPicture: Bool = true) async {
        guard !bar.isOpen else { return }
        Scanner.toggleMore()
        if !forPicture {
            var last: [CGRect] = []
            for _ in 0..<20 {
                try? await Task.sleep(for: .milliseconds(50))
                let now = look().items.map(\.frame)
                if bar.isOpen, now == last { return }
                last = now
            }
            return
        }
        for _ in 0..<7 { try? await Task.sleep(for: .milliseconds(100)); look() }   // the app's menus fade out first
    }
    func close() { if look().isOpen { Scanner.toggleMore() } }

    func press(_ i: MenuItem, right: Bool = false) {
        Panels.shared.closeAll()
        guard canPress else { SettingsWindow.show(); return }
        look()
        Task {
            let real = right ? true : await Task.detached { Presser.needsClick(i) }.value
            guard real else { DispatchQueue.global(qos: .userInitiated).async { Presser.press(i) }; return }
            let wasOpen = bar.isOpen, before = Scanner.dropdowns()
            guard let now = bar.items.first(where: { $0.id == i.id }) else { return }
            if !now.isDrawn { await open(forPicture: false) }
            guard let now = bar.items.first(where: { $0.id == i.id }), now.isDrawn else { return }
            DispatchQueue.global(qos: .userInitiated).async { Presser.click(now, right: right) }
            guard !wasOpen, bar.isOpen else { return }
            var quiet = 0
            try? await Task.sleep(for: .milliseconds(500))
            while quiet < 2 {
                try? await Task.sleep(for: .milliseconds(250))
                quiet = Scanner.dropdowns().isSubset(of: before) ? quiet + 1 : 0
            }
            close()
        }
    }
}

enum Prefs {
    static let d = UserDefaults.standard
    static func register() {
        d.register(defaults: ["button": Surface.shelf.rawValue, "hover": Surface.notch.rawValue, "scroll": true, "hotkey": true, "showCount": true, "hide": false, "keep": 4,
                             "freshen": true, "updateCheck": true, "shortcutKey": 49, "shortcutMods": 6144, "shortcutView": Surface.finder.rawValue])   // ⌃⌥Space
    }
    static var button: Surface { Surface(rawValue: d.string(forKey: "button") ?? "") ?? .shelf }
    static var shortcutView: Surface { Surface(rawValue: d.string(forKey: "shortcutView") ?? "") ?? .finder }
    static var hover: Surface? { Surface(rawValue: d.string(forKey: "hover") ?? "") }
    static var names: [String: String] {
        get { d.dictionary(forKey: "itemNames") as? [String: String] ?? [:] }
        set { d.set(newValue, forKey: "itemNames") }
    }
}
