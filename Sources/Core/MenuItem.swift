import CoreGraphics
import Foundation

/// One status item as macOS lays it out. Frames use global display
/// coordinates: origin at the primary display's top-left, y grows downward.
struct MenuItem: Identifiable, Equatable {
    var id: CGWindowID
    var frame: CGRect
    var isDrawn: Bool
    /// Process that owns the window (Control Center on macOS 26).
    var ownerPID: pid_t
    var isSystem = false
    var name: String?
    /// The app behind the item, known only with Accessibility.
    var appPID: pid_t?
}

struct StatusWindow: Equatable {
    var id: CGWindowID
    var frame: CGRect
    var isOnScreen: Bool
    var ownerPID: pid_t
    var ownerName: String
    var title: String
}

/// A status item as Accessibility reports it.
struct ExtraInfo: Equatable {
    var frame: CGRect
    var name: String
    var pid: pid_t
}

struct NotchArea: Equatable {
    /// The display's frame in global top-left coordinates.
    var screen: CGRect
    var notch: CGRect
}

enum Layout {
    static let systemTitles: Set<String> = ["Battery", "WiFi", "Clock", "BentoBox-0", "Bluetooth", "Sound", "Siri", "Spotlight", "TextInputMenu", "ScreenMirroring", "Display", "FocusModes", "NowPlaying", "UserSwitcher", "AudioVideoModule", "Hearing", "KeyboardBrightness", "AccessibilityShortcuts"]

    /// Keeps the windows that are status items in this display's menu bar,
    /// left to right, and names them from the Accessibility list when there is one.
    static func items(windows: [StatusWindow], extras: [ExtraInfo], in area: NotchArea, excluding ownFrames: [CGRect] = []) -> [MenuItem] {
        let bar = area.screen
        return windows.filter { w in
            w.frame.width > 1 && w.frame.width < bar.width / 2
                && w.frame.height >= 18 && w.frame.height <= 60
                && abs(w.frame.minY - bar.minY) <= 6
                && w.frame.midX >= bar.minX && w.frame.midX <= bar.maxX
                && !ownFrames.contains { $0.contains(CGPoint(x: w.frame.midX, y: $0.midY)) }
        }
        .sorted { $0.frame.minX < $1.frame.minX }
        .map { w in
            let extra = extras.filter { w.frame.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }
                .min { abs($0.frame.midX - w.frame.midX) < abs($1.frame.midX - w.frame.midX) }
            return MenuItem(id: w.id, frame: w.frame, isDrawn: w.isOnScreen, ownerPID: w.ownerPID,
                            isSystem: systemTitles.contains(w.title), name: extra?.name, appPID: extra?.pid)
        }
    }

    /// Items macOS left out. When nothing is drawn the whole bar is away
    /// (full screen), which says nothing about the notch.
    static func hidden(_ items: [MenuItem]) -> [MenuItem] {
        guard items.contains(where: \.isDrawn) else { return [] }
        return items.filter { !$0.isDrawn && !$0.isSystem }
    }

    /// Where the scrolling strip goes: from the notch to the first system item
    /// of the unbroken run at the right end that must stay put.
    static func stripFrame(_ items: [MenuItem], in area: NotchArea) -> CGRect {
        let systemX = items.filter { $0.isSystem && $0.isDrawn }.map(\.frame.minX).min()
        let right = systemX ?? area.screen.maxX - 160
        let left = area.notch.maxX
        return CGRect(x: left, y: area.screen.minY, width: max(120, right - left), height: area.notch.height)
    }

    /// Items the strip scrolls through: everything left of the system items.
    static func stripItems(_ items: [MenuItem], strip: CGRect) -> [MenuItem] {
        items.filter { !$0.isSystem && $0.frame.midX < strip.maxX }
    }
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

/// A 16×16 one-bit picture of an icon. Lets a name the user gave an item
/// find it again after a restart, when macOS has given it a new window.
struct Fingerprint: Codable, Equatable {
    var bits: [UInt64]
    var width: Int

    init(alpha: [UInt8], width: Int) {
        var b = [UInt64](repeating: 0, count: 4)
        for (i, a) in alpha.prefix(256).enumerated() where a > 90 { b[i / 64] |= 1 << UInt64(i % 64) }
        bits = b
        self.width = width
    }

    func distance(_ o: Fingerprint) -> Int { zip(bits, o.bits).reduce(0) { $0 + ($1.0 ^ $1.1).nonzeroBitCount } }

    func matches(_ o: Fingerprint) -> Bool { abs(width - o.width) <= 6 && distance(o) <= 14 }
}

struct SavedName: Codable, Equatable { var print: Fingerprint; var name: String }

enum Names {
    static func lookup(_ p: Fingerprint, in saved: [SavedName]) -> String? {
        saved.filter { $0.print.matches(p) }.min { $0.print.distance(p) < $1.print.distance(p) }?.name
    }

    static func set(_ name: String, for p: Fingerprint, in saved: [SavedName]) -> [SavedName] {
        let rest = saved.filter { !$0.print.matches(p) }
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? rest : rest + [SavedName(print: p, name: n)]
    }
}
