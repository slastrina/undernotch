import XCTest

final class CoreTests: XCTestCase {
    // Numbers measured on a 16-inch MacBook Pro, macOS 26.6.
    let area = NotchArea(screen: CGRect(x: 0, y: 0, width: 1728, height: 1117), notch: CGRect(x: 771, y: 0, width: 185, height: 32))
    func win(_ id: UInt32, _ x: CGFloat, _ w: CGFloat, _ on: Bool, _ title: String = "Item-0", y: CGFloat = 0, h: CGFloat = 33) -> StatusWindow {
        StatusWindow(id: id, frame: CGRect(x: x, y: y, width: w, height: h), isOnScreen: on, ownerPID: 1, ownerName: "Control Center", title: title)
    }
    var bar: [StatusWindow] {
        [win(9, 1568, 162, true, "Clock"), win(8, 1488, 38, true, "WiFi"), win(7, 1450, 38, true), win(6, 1374, 76, true, "Battery"),
         win(5, 1340, 34, true), win(4, 1013, 60, true), win(3, 968, 45, false), win(2, 930, 38, false), win(1, 870, 60, false)]
    }

    func testHiddenItemsAreTheUndrawnOnesLeftToRight() {
        XCTAssertEqual(Layout.hidden(Layout.items(windows: bar, extras: [], in: area)).map(\.id), [1, 2, 3])
    }
    func testDividerHidesWhatIsLeftOfIt() {
        let d = CGRect(x: 1312, y: 0, width: 24, height: 33)
        // Wider than notch to clock, so macOS cannot fit it in and move it.
        XCTAssertEqual(Layout.stretch(Layout.items(windows: bar, extras: [], in: area), in: area), 1568 - 956 + 40)
        XCTAssertEqual(Layout.stretch([], in: area), 1728 - 956 + 40)
        XCTAssertEqual(Layout.kept(Layout.items(windows: bar, extras: [], in: area), divider: d), 2)
    }
    func testSystemItemsCountOnlyBehindTheDivider() {
        let b = [win(1, 700, 38, false, "WiFi"), win(2, 1500, 38, true)]
        let items = Layout.items(windows: b, extras: [], in: area)
        XCTAssertTrue(Layout.hidden(items).isEmpty)
        XCTAssertEqual(Layout.hidden(items, divider: CGRect(x: 916, y: 0, width: 400, height: 33)).map(\.name), ["Wi-Fi"])
    }
    func testFindsItemsPushedPastTheLeftEdge() {
        let b = bar + [win(30, -300, 38, false), win(31, -300, 38, true)]
        XCTAssertEqual(Layout.items(windows: b, extras: [], in: area, pushed: 2000).first?.id, 30)
        XCTAssertEqual(Layout.items(windows: b, extras: [], in: area).count, bar.count)
        XCTAssertEqual(Layout.items(windows: b, extras: [], in: area, pushed: 2000).count, bar.count + 1)
    }
    func testEasedDividerAndFillerReachTheNotch() {
        func ends(_ right: CGFloat, _ end: CGFloat) -> [CGFloat] {
            let e = Layout.eased(right: right, end: end, in: area)
            return [right - e.divider - 16, right - e.divider - 16 - e.filler - 16]
        }
        XCTAssertEqual(ends(1192, 966), [1066, 966])
        XCTAssertEqual(ends(1050, 966), [1026, 966])   // little room: the filler takes it
        XCTAssertEqual(ends(1192, 1100), [1125, 1100])
    }
    func testDividerPositionCountsWidthsFromTheRight() {
        let items = Layout.items(windows: bar, extras: [], in: area)
        // Clock 162, WiFi 38, one item 38, then Battery 76 and another item 34.
        XCTAssertEqual(Layout.position(items, keep: 1), 162 + 38 + 38 + 32)
        XCTAssertEqual(Layout.parked(items, keep: 6, in: area), 1728 - 870 + 60)
        XCTAssertNil(Layout.parked(items, keep: 7, in: area))
        XCTAssertEqual(Layout.width(items, from: 1, to: 3), 34 + 60)
        XCTAssertEqual(Layout.width(items, from: 3, to: 2), -60)
        XCTAssertEqual(Layout.width(items, from: 2, to: 2), 0)
        XCTAssertEqual(Layout.position(items, keep: 2), 162 + 38 + 38 + 76 + 34 + 32)
    }
    func testShelfRows() {
        XCTAssertEqual(Layout.rows([40, 40, 40, 90, 10], width: 100) { CGFloat($0) }, [[40, 40], [40], [90, 10]])
        XCTAssertEqual(Layout.rows([200], width: 100) { CGFloat($0) }, [[200]])
        XCTAssertTrue(Layout.rows([Int](), width: 100) { CGFloat($0) }.isEmpty)
    }
    func testNothingHiddenWhenWholeBarIsAway() {
        let away = bar.map { w in var w = w; w.isOnScreen = false; return w }
        XCTAssertTrue(Layout.hidden(Layout.items(windows: away, extras: [], in: area)).isEmpty)
    }
    func testIgnoresWindowsThatAreNotStatusItems() {
        let odd = [win(20, 758, 734, false, y: 28, h: 414), win(21, 100, 1200, true), win(22, 2000, 38, true)]
        XCTAssertEqual(Layout.items(windows: bar + odd, extras: [], in: area).count, bar.count)
    }
    func testOwnItemIsLeftOut() {
        let items = Layout.items(windows: bar, extras: [], in: area, excluding: [CGRect(x: 1340, y: 0, width: 34, height: 24)])
        XCTAssertFalse(items.contains { $0.id == 5 })
    }
    func testNamesComeFromTheExtraInsideTheWindow() {
        let items = Layout.items(windows: bar, extras: [ExtraInfo(frame: CGRect(x: 877, y: 4.5, width: 46, height: 24), name: "Docker", pid: 42)], in: area)
        XCTAssertEqual(items.first?.name, "Docker")
        XCTAssertEqual(items.first?.appPID, 42)
        XCTAssertNil(items[1].name)
    }
    func testStripStopsAtFirstSystemItem() {
        let items = Layout.items(windows: bar, extras: [], in: area)
        let strip = Layout.stripFrame(items, in: area)
        XCTAssertEqual(strip.minX, 956); XCTAssertEqual(strip.maxX, 1374)
        XCTAssertEqual(Layout.stripItems(items, strip: strip).map(\.id), [1, 2, 3, 4, 5])
    }
    func rank(_ n: [String], _ q: String, hidden: Set<String> = []) -> [String] { Finder.rank(n, query: q, name: { $0 }, hidden: hidden.contains) }
    func testRanking() {
        XCTAssertEqual(rank(["Tailscale", "Google Drive", "Docker", "Rex"], "dr"), ["Google Drive", "Docker"])
        XCTAssertEqual(rank(["Docker", "Drive"], "D", hidden: ["Drive"]), ["Drive", "Docker"])
        XCTAssertEqual(rank(["Café"], "cafe"), ["Café"])
        XCTAssertEqual(rank(["Rex"], "zz"), [])
        XCTAssertEqual(rank(["A", "B"], ""), ["A", "B"])
    }
    func testNamesSurviveSmallIconChangesOnly() {
        var a = [UInt8](repeating: 0, count: 256); for i in 40..<120 { a[i] = 255 }
        var b = a; for i in 40..<48 { b[i] = 0 }
        var c = a; for i in 0..<256 { c[i] = 255 - a[i] }
        let saved = Names.set(" VPN ", for: Fingerprint(alpha: a, width: 38), in: [])
        XCTAssertEqual(Names.lookup(Fingerprint(alpha: b, width: 40), in: saved), "VPN")
        XCTAssertNil(Names.lookup(Fingerprint(alpha: c, width: 38), in: saved))
        XCTAssertNil(Names.lookup(Fingerprint(alpha: a, width: 80), in: saved))
        XCTAssertTrue(Names.set("", for: Fingerprint(alpha: a, width: 38), in: saved).isEmpty)
    }
}
