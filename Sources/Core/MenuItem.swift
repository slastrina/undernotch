import CoreGraphics
import Foundation

/// One entry of the menu bar as macOS's MenuBarAgent lists it. Frames use global
/// display coordinates: origin at the primary display's top-left, y grows downward.
struct BarEntry: Equatable {
    enum Kind: Equatable {
        case app, own
        /// Battery, clock and so on, with the last part of their identifier.
        case system(String)
        /// The « that macOS shows when icons do not fit, and » once pressed.
        case more(open: Bool)
    }
    var kind: Kind
    var frame: CGRect
    var pid: pid_t = 0
    /// What the item says about itself: a title such as "53%", or a description.
    var label = ""
    var appName: String?
    var bundleID: String?
}

struct MenuItem: Identifiable, Equatable {
    /// The app's process and which of its items this is. macOS gives items no id.
    var id: String
    /// The same with the bundle identifier, which outlives a restart.
    var key: String
    var frame: CGRect
    /// False while it is stacked behind the «.
    var isDrawn: Bool
    var isSystem = false
    /// The clock and Control Centre stay where they are.
    var isMovable = true
    var name: String
    var appPID: pid_t?
}

struct NotchArea: Equatable {
    /// The display's frame in global top-left coordinates.
    var screen: CGRect
    var notch: CGRect
}

/// The menu bar at one moment, left to right.
struct Bar: Equatable {
    var items: [MenuItem] = []
    /// How many of `items` are left of our divider, when there is one.
    var behind: Int?
    var more: CGRect?
    /// The hidden items are laid out left of the notch, over the app's menus.
    var isOpen = false

    static let systemNames = ["battery": "Battery", "wifi": "Wi-Fi", "clock": "Clock", "controlcenter": "Control Centre", "bluetooth": "Bluetooth", "sound": "Sound", "siri": "Siri", "spotlight": "Spotlight", "display": "Display", "focusmode": "Focus", "nowplaying": "Now Playing"]

    init() {}

    /// `divider` is our blank item's own frame.
    init(_ entries: [BarEntry], divider: CGRect? = nil) {
        for e in entries { if case .more(let open) = e.kind { more = e.frame; isOpen = open } }
        let end = isOpen ? nil : more?.maxX
        // Behind the « every item ends at the same place, in the order macOS lists them.
        func stacked(_ e: BarEntry) -> Bool { end.map { abs(e.frame.maxX - $0) <= 4 } ?? false }
        let sorted = entries.enumerated().filter { if case .more = $0.element.kind { false } else { true } }
            .map { (n: $0.offset, x: stacked($0.element) ? -.infinity : $0.element.frame.minX, e: $0.element) }
            .sorted { ($0.x, $0.n) < ($1.x, $1.n) }.map(\.e)
        let own = divider.flatMap { d in
            sorted.indices.filter { sorted[$0].kind == .own && off(sorted[$0].frame, d) < 24 }.min { off(sorted[$0].frame, d) < off(sorted[$1].frame, d) }
        }
        var count: [pid_t: Int] = [:], seen: [pid_t: Int] = [:]
        for e in sorted where e.kind == .app { count[e.pid, default: 0] += 1 }
        for (i, e) in sorted.enumerated() {
            if i == own { behind = items.count }
            switch e.kind {
            case .own, .more: continue
            case .system(let id):
                items.append(MenuItem(id: id, key: id, frame: e.frame, isDrawn: !stacked(e), isSystem: true, isMovable: !["clock", "controlcenter"].contains(id), name: Self.systemNames[id] ?? id.capitalized))
            case .app:
                let n = seen[e.pid, default: 0]; seen[e.pid] = n + 1
                let app = e.appName ?? "Item", several = count[e.pid]! > 1
                items.append(MenuItem(id: "\(e.pid)#\(n)", key: "\(e.bundleID ?? app)#\(n)", frame: e.frame, isDrawn: !stacked(e),
                                      name: !several ? app : e.label.isEmpty ? "\(app) \(n + 1)" : e.label, appPID: e.pid))
            }
        }
    }

    /// Left of the divider by choice, or behind the « for want of room.
    func hidden(in area: NotchArea) -> [MenuItem] {
        items.enumerated().filter { n, i in n < behind ?? 0 || !i.isDrawn || (isOpen && i.frame.midX < area.notch.minX) }.map(\.element)
    }

    /// Items right of the divider, leaving out the system's own.
    var kept: Int { items.dropFirst(behind ?? 0).filter { !$0.isSystem }.count }

    /// An item that should be hidden shows beside the notch.
    func leaks(in area: NotchArea) -> Bool { items.prefix(behind ?? 0).contains { $0.isDrawn && $0.frame.midX > area.notch.maxX } }
}

private func off(_ a: CGRect, _ b: CGRect) -> CGFloat { abs(a.minX - b.minX) + abs(a.maxX - b.maxX) }

enum Layout {
    /// The divider's length while it hides nothing. macOS adds 16 points.
    static let dividerLength: CGFloat = 8

    /// The saved position that should put the divider left of `keep` items: how
    /// far that is from the right edge, plus about half an item (measured).
    /// Our own button does not count.
    static func position(_ items: [MenuItem], keep: Int) -> Double {
        var left = keep, width: CGFloat = 0
        for i in items.reversed() {
            if !i.isSystem { if left == 0 { break }; left -= 1 }
            width += i.frame.width
            if left == 0, !i.isSystem { break }
        }
        return Double(width) + 32
    }

    /// How much further left the divider goes to keep `to` items instead of `from`.
    static func width(_ items: [MenuItem], from: Int, to: Int) -> Double {
        let own = Array(items.filter { !$0.isSystem }.reversed())
        guard max(from, to) <= own.count, min(from, to) >= 0 else { return 0 }
        let sum = own[min(from, to)..<max(from, to)].reduce(0) { $0 + Double($1.frame.width) }
        return to > from ? sum : -sum
    }

    /// Long enough that nothing left of the divider fits beside the notch, and
    /// no longer: macOS lays the hidden items out left of the notch and leaves
    /// out those that would not fit there, and a long divider takes their room.
    static func stretch(right: CGFloat, in area: NotchArea, extra: CGFloat = 0) -> CGFloat {
        max(dividerLength, right - area.notch.maxX - 76 + extra)
    }

    /// Where the scrolling strip goes: from the notch to the first system item.
    static func stripFrame(_ items: [MenuItem], in area: NotchArea) -> CGRect {
        let systemX = items.filter { $0.isSystem && $0.isDrawn && $0.frame.minX > area.notch.maxX }.map(\.frame.minX).min()
        let right = systemX ?? area.screen.maxX - 160
        let left = area.notch.maxX
        return CGRect(x: left, y: area.screen.minY, width: max(120, right - left), height: area.notch.height)
    }

    /// Splits items into rows no wider than `width`, each kept in order.
    static func rows<T>(_ items: [T], width: CGFloat, size: (T) -> CGFloat) -> [[T]] {
        var out: [[T]] = [], used: CGFloat = 0
        for i in items {
            let w = size(i)
            if out.isEmpty || used + w > width { out.append([]); used = 0 }
            out[out.count - 1].append(i); used += w
        }
        return out
    }

    /// Items the strip scrolls through: every app's.
    static func stripItems(_ items: [MenuItem]) -> [MenuItem] { items.filter { !$0.isSystem } }
}

enum Finder {
    /// Best first: name starts with the query, a word starts with it, it is
    /// contained, then its letters appear in order. Hidden items win ties.
    static func rank<T>(_ items: [T], query: String, name: (T) -> String, hidden: (T) -> Bool) -> [T] {
        let q = fold(query)
        func score(_ item: T) -> Int? {
            let n = fold(name(item))
            if q.isEmpty { return 0 }
            if n.hasPrefix(q) { return 0 }
            if n.split(separator: " ").contains(where: { $0.hasPrefix(q) }) { return 1 }
            if n.contains(q) { return 2 }
            var rest = q[...]
            for c in n where c == rest.first { rest = rest.dropFirst() }
            return rest.isEmpty ? 3 : nil
        }
        return items.enumerated().compactMap { i, item in score(item).map { (i, item, $0) } }
            .sorted { a, b in
                if a.2 != b.2 { return a.2 < b.2 }
                if hidden(a.1) != hidden(b.1) { return hidden(a.1) }
                return a.0 < b.0
            }
            .map(\.1)
    }

    private static func fold(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespaces).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
