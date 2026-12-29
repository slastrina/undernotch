import Foundation

enum Release {
    /// "v1.10.2" as numbers. Nil for anything else, a beta included.
    static func parse(_ s: String) -> [Int]? {
        let parts = (s.hasPrefix("v") ? String(s.dropFirst()) : s).split(separator: ".", omittingEmptySubsequences: false)
        let n = parts.compactMap { p in p.allSatisfy(\.isASCII) && p.allSatisfy(\.isNumber) ? Int(p) : nil }
        return n.count == parts.count && (1...3).contains(n.count) ? n + Array(repeating: 0, count: 3 - n.count) : nil
    }

    static func isNewer(_ a: String, than b: String) -> Bool {
        guard let a = parse(a), let b = parse(b) else { return false }
        return b.lexicographicallyPrecedes(a)
    }

    /// Once a day, or at launch when the last check is over 12 hours old. A clock set back does not stop it.
    static func isDue(last: Date, now: Date, atLaunch: Bool) -> Bool {
        let age = now.timeIntervalSince(last)
        return age < 0 || age >= (atLaunch ? 12 : 24) * 3600
    }
}

enum Pictures {
    /// Taking new pictures opens the « for a moment, so it waits until nobody has touched the Mac for a while,
    /// and happens once per pause: left alone for hours, the bar stays still.
    static func isQuiet(idle: TimeInterval, age: TimeInterval) -> Bool { age >= 600 && idle >= 20 && idle < age }
}

enum Arrow { case left, right, up, down }

extension Layout {
    /// The item an arrow key leads to in rows of these lengths. The first press picks the first item.
    static func step(_ from: Int?, _ arrow: Arrow, rows: [Int]) -> Int? {
        let total = rows.reduce(0, +)
        guard total > 0 else { return nil }
        guard let from, from < total else { return 0 }
        switch arrow {
        case .left: return max(0, from - 1)
        case .right: return min(total - 1, from + 1)
        case .up, .down:
            var row = 0, start = 0
            while from >= start + rows[row] { start += rows[row]; row += 1 }
            let column = from - start
            if arrow == .up { return row == 0 ? from : start - rows[row - 1] + min(column, rows[row - 1] - 1) }
            return row == rows.count - 1 ? from : start + rows[row] + min(column, rows[row + 1] - 1)
        }
    }

    /// An icon dropped here goes back into the menu bar.
    static func isBar(_ p: CGPoint, in area: NotchArea) -> Bool {
        area.screen.contains(p) && p.y <= area.notch.maxY && p.x > area.notch.maxX
    }
}
