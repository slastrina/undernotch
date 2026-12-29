import XCTest

final class CoreTests: XCTestCase {
    // Numbers measured on a 16-inch MacBook Pro, macOS 27.3.1, in the order MenuBarAgent lists them.
    let area = NotchArea(screen: CGRect(x: 0, y: 0, width: 1728, height: 1117), notch: CGRect(x: 771, y: 0, width: 185, height: 32))
    func e(_ kind: BarEntry.Kind, _ x: CGFloat, _ w: CGFloat, _ pid: pid_t = 0, _ app: String? = nil, _ label: String = "") -> BarEntry {
        BarEntry(kind: kind, frame: CGRect(x: x, y: 0, width: w, height: 33), pid: pid, label: label, appName: app, bundleID: app.map { "id." + $0 })
    }
    let divider = CGRect(x: 1008, y: 0, width: 225, height: 33)
    var kept: [BarEntry] { [e(.system("battery"), 1421, 26), e(.system("clock"), 1581, 126), e(.app, 1241, 68, 5, "Usage"), e(.app, 1309, 34, 6, "Board"), e(.own, 1390, 31)] }
    var closed: [BarEntry] { [e(.app, 1195, 38, 1, "Rex"), e(.app, 1177, 56, 2, "Many", "CC"), e(.app, 1177, 56, 2, "Many", "BB"), e(.app, 1197, 36, 3, "Coffee"), e(.own, 1008, 225)] + kept + [e(.more(open: false), 1216, 18)] }
    var open: [BarEntry] { kept + [e(.own, 984, 225), e(.app, 715, 36, 3, "Coffee"), e(.app, 659, 56, 2, "Many", "BB"), e(.app, 603, 56, 2, "Many", "CC"), e(.app, 565, 38, 1, "Rex"), e(.more(open: true), 1216, 18)] }

    func testHiddenItemsKeepTheirOrder() {
        let b = Bar(closed, divider: divider)
        XCTAssertEqual(b.hidden(in: area).map(\.name), ["Rex", "CC", "BB", "Coffee"])
        XCTAssertEqual(b.kept, 2)
        XCTAssertFalse(b.leaks(in: area))
        XCTAssertFalse(b.hidden(in: area).contains(where: \.isDrawn))
    }
    func testOpeningTheBarChangesNothing() {
        let a = Bar(closed, divider: divider), b = Bar(open, divider: CGRect(x: 984, y: 0, width: 225, height: 33))
        XCTAssertEqual(b.hidden(in: area).map(\.id), a.hidden(in: area).map(\.id))
        XCTAssertEqual(b.kept, a.kept)
        XCTAssertTrue(b.isOpen)
    }
    func testOverflowWithoutADivider() {
        let b = Bar(closed)
        XCTAssertNil(b.behind)
        XCTAssertEqual(b.hidden(in: area).count, 4)
        XCTAssertTrue(Bar(kept).hidden(in: area).isEmpty)
    }
    func testNoticesAnItemThatStillFits() {
        let b = Bar([e(.own, 1105, 136), e(.app, 1061, 36, 3, "Coffee"), e(.more(open: false), 1042, 18), e(.app, 1022, 38, 1, "Rex")] + kept, divider: CGRect(x: 1105, y: 0, width: 136, height: 33))
        XCTAssertTrue(b.leaks(in: area))
        XCTAssertEqual(b.hidden(in: area).map(\.name), ["Rex", "Coffee"])
    }
    func testNamesAndKeys() {
        let b = Bar([e(.app, 1000, 30, 9, "Two"), e(.app, 1030, 30, 9, "Two", "Right"), e(.app, 1060, 30, 7)])
        XCTAssertEqual(b.items.map(\.name), ["Two 1", "Right", "Item"])
        XCTAssertEqual(b.items.map(\.key), ["id.Two#0", "id.Two#1", "Item#0"])
        XCTAssertEqual(Bar(kept).items.last?.name, "Clock")
    }
    func testDividerLength() {
        XCTAssertEqual(Layout.stretch(right: 1241, in: area), 209)
        XCTAssertEqual(Layout.stretch(right: 1241, in: area, extra: 23), 232)
        XCTAssertEqual(Layout.stretch(right: 980, in: area), Layout.dividerLength)
    }
    func testDividerPositionCountsWidthsFromTheRight() {
        let items = Bar(closed, divider: divider).items
        XCTAssertEqual(Layout.position(items, keep: 1), 126 + 26 + 34 + 32)
        XCTAssertEqual(Layout.width(items, from: 1, to: 3), 68 + 36)
        XCTAssertEqual(Layout.width(items, from: 3, to: 2), -36)
        XCTAssertEqual(Layout.width(items, from: 2, to: 9), 0)
    }
    func testStripStopsAtFirstSystemItem() {
        let items = Bar(closed, divider: divider).items, strip = Layout.stripFrame(items, in: area)
        XCTAssertEqual(strip.minX, 956); XCTAssertEqual(strip.maxX, 1421)
        XCTAssertEqual(Layout.stripItems(items).count, 6)
    }
    func testShelfRows() {
        XCTAssertEqual(Layout.rows([40, 40, 40, 90, 10], width: 100) { CGFloat($0) }, [[40, 40], [40], [90, 10]])
        XCTAssertEqual(Layout.rows([200], width: 100) { CGFloat($0) }, [[200]])
        XCTAssertTrue(Layout.rows([Int](), width: 100) { CGFloat($0) }.isEmpty)
    }
    func rank(_ n: [String], _ q: String, hidden: Set<String> = []) -> [String] { Finder.rank(n, query: q, name: { $0 }, hidden: hidden.contains) }
    func testRanking() {
        XCTAssertEqual(rank(["Tailscale", "Google Drive", "Docker", "Rex"], "dr"), ["Google Drive", "Docker"])
        XCTAssertEqual(rank(["Docker", "Drive"], "D", hidden: ["Drive"]), ["Drive", "Docker"])
        XCTAssertEqual(rank(["Café"], "cafe"), ["Café"])
        XCTAssertEqual(rank(["Rex"], "zz"), [])
        XCTAssertEqual(rank(["A", "B"], ""), ["A", "B"])
    }

    func testVersions() {
        XCTAssertTrue(Release.isNewer("v1.10.0", than: "1.9.3"))
        XCTAssertTrue(Release.isNewer("v2", than: "1.9.3"))
        XCTAssertFalse(Release.isNewer("v1.1.0", than: "1.1"))
        XCTAssertFalse(Release.isNewer("v1.0.9", than: "1.1.0"))
        for bad in ["", "v", "1.2-beta", "1..2", "1.2.3.4", "latest"] { XCTAssertNil(Release.parse(bad), bad) }
    }

    func testWhenToCheckForUpdates() {
        let now = Date()
        func due(_ hours: Double, _ launch: Bool) -> Bool { Release.isDue(last: now.addingTimeInterval(-hours * 3600), now: now, atLaunch: launch) }
        XCTAssertFalse(due(11, true)); XCTAssertTrue(due(13, true))
        XCTAssertFalse(due(13, false)); XCTAssertTrue(due(25, false))
        XCTAssertTrue(due(-5, false))
    }

    func testPicturesWaitForAPause() {
        XCTAssertTrue(Pictures.isQuiet(idle: 30, age: 700))
        XCTAssertFalse(Pictures.isQuiet(idle: 5, age: 700))      // in use
        XCTAssertFalse(Pictures.isQuiet(idle: 30, age: 300))     // still fresh
        XCTAssertFalse(Pictures.isQuiet(idle: 900, age: 800))    // nobody came back since
    }

    func testArrowKeys() {
        let rows = [3, 3, 1]
        XCTAssertEqual(Layout.step(nil, .down, rows: rows), 0)
        XCTAssertEqual(Layout.step(0, .left, rows: rows), 0)
        XCTAssertEqual(Layout.step(2, .right, rows: rows), 3)
        XCTAssertEqual(Layout.step(1, .down, rows: rows), 4)
        XCTAssertEqual(Layout.step(5, .down, rows: rows), 6)
        XCTAssertEqual(Layout.step(6, .down, rows: rows), 6)
        XCTAssertEqual(Layout.step(6, .up, rows: rows), 3)
        XCTAssertEqual(Layout.step(1, .up, rows: rows), 1)
        XCTAssertEqual(Layout.step(9, .up, rows: rows), 0)       // icons went away
        XCTAssertNil(Layout.step(nil, .down, rows: []))
    }

    func testOtherAppsAreMacAppsWithAWebPage() throws {
        let list = """
        {"schema": 1, "apps": [
          {"id": "undernotch", "name": "Undernotch", "description": "", "homepage": "https://iokig.com/undernotch", "sources": {"brew": "a"}},
          {"id": "one", "name": "One", "description": "d", "homepage": "https://iokig.com/one", "sources": {"brew": {"id": "a", "platforms": ["macos"]}}},
          {"id": "game", "name": "Game", "description": "", "homepage": "https://iokig.com/game", "sources": {"appstore": "x"}},
          {"id": "win", "name": "Win", "description": "", "homepage": "https://iokig.com/win", "platforms": ["windows"], "sources": {"brew": "a"}},
          {"id": "file", "name": "File", "description": "", "homepage": "file:///etc/hosts", "sources": {"brew": "a"}},
          {"id": "none", "name": "None", "description": "", "sources": {"brew": "a"}}]}
        """
        XCTAssertEqual(AppList.others(Data(list.utf8))?.map(\.id), ["one"])
        XCTAssertNil(AppList.others(Data("404: Not Found".utf8)))
        let bundled = try Data(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../Resources/iokig.json"))
        XCTAssertEqual(AppList.others(bundled)?.first?.id, "pakyard")
    }

    func testOnlyTheBarTakesAnIconBack() {
        let a = NotchArea(screen: CGRect(x: 0, y: 0, width: 1728, height: 1117), notch: CGRect(x: 770, y: 0, width: 188, height: 32))
        XCTAssertTrue(Layout.isBar(CGPoint(x: 1200, y: 10), in: a))
        XCTAssertFalse(Layout.isBar(CGPoint(x: 1200, y: 60), in: a))
        XCTAssertFalse(Layout.isBar(CGPoint(x: 400, y: 10), in: a))
    }
}
