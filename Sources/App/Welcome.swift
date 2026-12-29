import AppKit
import SwiftUI

/// The window for a new user: what Undernotch does, the choices to make, and a try at hiding an icon and bringing it back.
@MainActor final class Welcome: ObservableObject {
    static let shared = Welcome()
    enum Step: Int, CaseIterable { case access, open, hide, show, done }

    /// Kept, since macOS may restart the app after Screen Recording is allowed.
    @Published var step = Step(rawValue: Prefs.d.integer(forKey: "welcomeStep")) ?? .access {
        didSet { Prefs.d.set(step.rawValue, forKey: "welcomeStep"); begin() }
    }
    /// Colours the button in the menu bar while the step is about it.
    @Published private(set) var pointing = false
    /// What had been done when the step began.
    private(set) var hides = 0, shows = 0
    private var window: NSWindow?
    /// Quitting closes the window as well, but the guide has to carry on at the next start.
    var quitting = false

    func show() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: WelcomeView()))
            w.title = "Welcome to Undernotch"; w.styleMask = [.titled, .closable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden
            w.isReleasedWhenClosed = false; w.center()
            // Closing it early counts as done; quitting does not.
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in MainActor.assumeIsolated { Welcome.shared.ended() } }
            window = w
        }
        begin()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        Task { await Model.shared.refresh(full: true) }
    }

    func finish() { window?.close() }

    private func begin() {
        hides = Tidy.shared.hides; shows = Tidy.shared.shows
        pointing = step == .hide || step == .show
    }

    private func ended() {
        guard !quitting else { return }
        Prefs.d.set(true, forKey: "welcomed"); Prefs.d.removeObject(forKey: "welcomeStep")
        pointing = false; window = nil
        // The next time it is opened it begins at the start.
        DispatchQueue.main.async { self.step = .access; self.pointing = false; Prefs.d.removeObject(forKey: "welcomeStep") }
    }
}

struct WelcomeView: View {
    @ObservedObject var welcome = Welcome.shared
    @ObservedObject var model = Model.shared
    @ObservedObject var tidy = Tidy.shared
    @AppStorage("hide") var hide = false
    @AppStorage("button") var button = Surface.shelf.rawValue
    @AppStorage("hover") var hover = Surface.notch.rawValue
    @AppStorage("scroll") var scroll = true
    @AppStorage("hotkey") var hotkey = true
    @AppStorage("updateCheck") var updateCheck = true

    var body: some View {
        VStack(spacing: 0) {
            Demo(scene: scene).id(scene).frame(width: Demo.size.width, height: Demo.size.height).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                controls.padding(.top, 6)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 28).padding(.top, 20)
            footer
        }
        .frame(width: Demo.size.width, height: 600)
        .ignoresSafeArea()
        .onChange(of: hide) { Task { await tidy.update() } }
        .onChange(of: hotkey) { HotKey.update() }
        .onReceive(Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()) { _ in
            guard model.canPress != Permissions.canPress || model.canCapture != Permissions.canCapture else { return }
            Task { await model.refresh(full: true); await tidy.start() }
            Welcome.shared.show()   // back in front of System Settings
        }
    }

    private var scene: Demo.Scene {
        switch welcome.step {
        case .hide: .hide
        case .show: .show
        default: .view(Surface(rawValue: button) ?? .shelf)
        }
    }

    private var title: String {
        switch welcome.step {
        case .access: "Welcome to Undernotch"
        case .open: "How do you want to open it?"
        case .hide: "Hide an icon"
        case .show: "Bring an icon back"
        case .done: "You're all set"
        }
    }

    private var text: String {
        switch welcome.step {
        case .access: "Reach the menu bar icons your notch hides, and put away the ones you rarely need. It needs your permission for two things."
        case .open: "Pick what a click on the Undernotch button opens. The picture above shows each one."
        case .hide: "Hold ⌘ and drag any app's icon in the menu bar onto the Undernotch button. It still works from there, it just stops taking up room."
        case .show: "Open the shelf or the notch panel and drag an icon out of it, up onto the menu bar. No key needed."
        case .done: "Click the button for your hidden icons. Click an icon there for its menu, or right-click it. Right-click the button itself for Settings and this guide."
        }
    }

    @ViewBuilder private var controls: some View {
        switch welcome.step {
        case .access:
            if model.area == nil { note("This Mac has no display with a notch turned on, so there is nothing for Undernotch to do yet.", "exclamationmark.triangle") }
            PermissionRow(title: "Accessibility", why: "To find your menu bar icons and open their menus.", on: model.canPress) { Permissions.askPress() }
            Divider()
            PermissionRow(title: "Screen Recording", why: "To show each item's real icon. Pictures never leave your Mac. macOS may ask to reopen Undernotch; you'll carry on here.", on: model.canCapture) { Permissions.askCapture() }
        case .open:
            Picker("Click the button", selection: $button) { ForEach(Surface.allCases) { Text($0.title).tag($0.rawValue) } }.pickerStyle(.segmented).labelsHidden()
            row("Point at the notch") {
                Picker("Point at the notch", selection: $hover) {
                    Text("Nothing").tag("none")
                    Text(Surface.notch.title).tag(Surface.notch.rawValue)
                    Text(Surface.shelf.title).tag(Surface.shelf.rawValue)
                }.labelsHidden().fixedSize()
            }
            row("Scroll on the menu bar for the scrolling strip") { Toggle("Scroll on the menu bar for the scrolling strip", isOn: $scroll).labelsHidden().toggleStyle(.switch).controlSize(.small) }
            row("Open with a keyboard shortcut") { Toggle("Open with a keyboard shortcut", isOn: $hotkey).labelsHidden().toggleStyle(.switch).controlSize(.small) }
            if hotkey { ShortcutField() }
        case .hide:
            attempt(done: tidy.hides > welcome.hides, "Hidden. Nicely done.", busy: "Hiding it…") {
                Text("Your turn: hold ⌘ and drop an icon on \(Image(systemName: "chevron.down.square")) in the menu bar.")
                    .accessibilityLabel("Your turn: hold Command and drop an icon on the Undernotch button in the menu bar.")
            }
            row("Or keep only the icons nearest the clock") { Toggle("Keep only the icons nearest the clock", isOn: $hide).labelsHidden().toggleStyle(.switch).controlSize(.small).disabled(tidy.busy || model.area == nil || !model.canPress) }
            if hide { KeepStepper() }
        case .show:
            attempt(done: tidy.shows > welcome.shows, "It's back in the menu bar.", busy: "Bringing it back…") {
                if model.hidden.isEmpty { Text("Nothing is hidden right now. Go back a step to hide an icon first.") } else {
                    HStack {
                        Text("Your turn: open the shelf and drag an icon onto the menu bar.")
                        Spacer()
                        Button("Open Shelf") { Panels.shared.show(.shelf) }
                    }
                }
            }
        case .done:
            LoginToggle(asSwitch: true)
            row("Check for updates once a day") { Toggle("Check for updates once a day", isOn: $updateCheck).labelsHidden().toggleStyle(.switch).controlSize(.small) }
            Divider()
            MoreAppsView()
        }
    }

    private var footer: some View {
        ZStack {
            HStack(spacing: 7) {
                ForEach(Welcome.Step.allCases, id: \.self) { s in Circle().fill(s == welcome.step ? Look.accent : Color.secondary.opacity(0.3)).frame(width: 7, height: 7) }
            }
            .accessibilityElement().accessibilityLabel("Step \(welcome.step.rawValue + 1) of \(Welcome.Step.allCases.count)")
            HStack {
                if let back = Welcome.Step(rawValue: welcome.step.rawValue - 1) { Button("Back") { welcome.step = back } }
                Spacer()
                if let next = Welcome.Step(rawValue: welcome.step.rawValue + 1) {
                    Button(isWaiting ? "Skip" : "Continue") { welcome.step = next }.keyboardShortcut(.defaultAction)
                } else { Button("Done") { welcome.finish() }.keyboardShortcut(.defaultAction) }
            }
            .controlSize(.large).disabled(tidy.busy)
        }
        .padding(.horizontal, 28).padding(.bottom, 4).padding(.top, 10)
    }

    /// The step asks for something that has not been done.
    private var isWaiting: Bool {
        switch welcome.step {
        case .access: !model.canPress
        case .hide: tidy.hides == welcome.hides
        case .show: tidy.shows == welcome.shows
        default: false
        }
    }

    private func row<C: View>(_ label: String, @ViewBuilder _ control: () -> C) -> some View {
        HStack { Text(label).accessibilityHidden(true); Spacer(); control() }
    }

    private func note(_ text: String, _ symbol: String) -> some View { Label(text, systemImage: symbol).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }

    /// Where the user tries it for real.
    private func attempt<C: View>(done: Bool, _ praise: String, busy: String, @ViewBuilder _ ask: () -> C) -> some View {
        Group {
            if model.area == nil { note("This needs a display with a notch.", "exclamationmark.triangle") }
            else if !model.canPress { PermissionRow(title: "Accessibility is off", why: "Undernotch needs it to move icons.", on: false) { Permissions.askPress() } }
            else if tidy.busy { HStack(spacing: 10) { ProgressView().controlSize(.small); Text(busy) } }
            else if done { Label(praise, systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
            else { ask() }
        }
        .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading).padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Look.accent.opacity(0.1)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Look.accent.opacity(0.35)))
    }
}

/// A drawing of the menu bar that plays one of the gestures over and over, with the user's own icons where there are pictures of them.
struct Demo: View {
    enum Scene: Hashable { case view(Surface), hide, show }
    static let size = CGSize(width: 560, height: 210)
    private static let length = 4.6
    let scene: Scene
    @ObservedObject var model = Model.shared
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var began = Date()

    private let top: CGFloat = 38, middle: CGFloat = 55, notch: CGFloat = 230, button: CGFloat = 446
    /// Where the icons that show are, and the free place a returning one gets.
    private let places: [CGFloat] = [412, 380, 348]

    var body: some View {
        TimelineView(.animation(paused: still)) { c in
            let t = still ? 0.62 : c.date.timeIntervalSince(began).truncatingRemainder(dividingBy: Self.length) / Self.length
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: [Look.accent.opacity(0.85), Color(red: 0.45, green: 0.2, blue: 0.42)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Rectangle().fill(Look.panel.opacity(0.94)).frame(height: top + 34)
                bar(max(0, t))
            }
            .foregroundStyle(.white).environment(\.colorScheme, .dark)
        }
        .clipped()
    }

    @ViewBuilder private func bar(_ t: Double) -> some View {
        let icons = icons
        UnevenRoundedRectangle(bottomLeadingRadius: 9, bottomTrailingRadius: 9).fill(.black).frame(width: 100, height: 34).position(x: notch, y: middle)
        Text("9:41").font(.system(size: 13, weight: .medium)).position(x: 510, y: middle)
        switch scene {
        case .view(let s): opening(s, t, icons)
        case .hide: hiding(t, icons)
        case .show: showing(t, icons)
        }
    }

    // MARK: The three stories

    @ViewBuilder private func opening(_ s: Surface, _ t: Double, _ icons: [Glyph]) -> some View {
        let shown = ramp(t, 0.27, 0.33) * (1 - ramp(t, 0.93, 0.98))
        let slide = s == .strip ? 128 * ramp(t, 0.36, 0.62) * (1 - ramp(t, 0.9, 0.98)) : 0
        ZStack {
            ForEach(0..<3) { n in icons[n].position(x: places[n] + slide, y: middle) }
            if s == .strip { ForEach(3..<7) { n in icons[n].position(x: 316 - 32 * CGFloat(n - 3) + slide, y: middle) } }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .mask(alignment: .topLeading) { Rectangle().frame(width: 142, height: 200).offset(x: 286) }
        undernotch(4, lit: false)
        switch s {
        case .shelf: shelf(icons[3..<7], shown)
        case .notch:
            HStack(spacing: 4) { ForEach(3..<7) { n in VStack(spacing: 5) { icons[n]; Capsule().fill(.white.opacity(0.35)).frame(width: 26, height: 4) }.frame(width: 46) } }
                .padding(.top, 30).frame(width: 230, height: 104).background(.black)
                .clipShape(Growing(progress: shown, start: CGSize(width: 100, height: 34))).opacity(shown > 0 ? 1 : 0)
                .position(x: notch, y: top + 52)
        case .strip: EmptyView()
        case .finder:
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) { Image(systemName: "magnifyingglass").opacity(0.6); Text(String("ti".prefix(Int(3 * ramp(t, 0.42, 0.6))))); Spacer() }.font(.system(size: 13))
                ForEach(t > 0.55 ? 3..<4 : 3..<5, id: \.self) { n in
                    HStack(spacing: 8) { icons[n].frame(width: 26); Capsule().fill(.white.opacity(0.35)).frame(width: n == 3 ? 70 : 96, height: 5); Spacer() }
                        .frame(height: 26).background(RoundedRectangle(cornerRadius: 6).fill(.white.opacity(n == 3 ? 0.16 : 0)))
                }
                Spacer(minLength: 0)
            }
            .padding(10).frame(width: 230, height: 106).background(RoundedRectangle(cornerRadius: 12).fill(Look.panel))
            .opacity(shown).position(x: notch, y: 144)
        }
        pointer(x: 300 + (button - 300) * ramp(t, 0.04, 0.2), y: 150 - 92 * ramp(t, 0.04, 0.2), down: t > 0.23 && t < 0.27)
    }

    @ViewBuilder private func hiding(_ t: Double, _ icons: [Glyph]) -> some View {
        let go = ramp(t, 0.3, 0.55), dropped = t > 0.62, gone = ramp(t, 0.62, 0.68)
        let x = places[1] + (button - places[1]) * go
        icons[0].position(x: places[0], y: middle)
        // The icon left of it closes the gap.
        icons[2].position(x: places[2] + 32 * gone, y: middle)
        undernotch(dropped ? 5 : 4, lit: t > 0.48 && t < 0.68)
        icons[1].scaleEffect(1 + 0.25 * ramp(t, 0.24, 0.3) - 1.0 * gone).opacity(1 - gone).position(x: x, y: middle + 7 * go * (1 - gone))
        key("⌘ hold", pressed: t > 0.16 && t < 0.7)
        pointer(x: t < 0.3 ? 300 + (places[1] - 300) * ramp(t, 0.04, 0.2) : x, y: t < 0.3 ? 150 - 90 * ramp(t, 0.04, 0.2) : middle + 5 + 7 * go, down: t > 0.24 && t < 0.62)
    }

    @ViewBuilder private func showing(_ t: Double, _ icons: [Glyph]) -> some View {
        let go = ramp(t, 0.32, 0.58), landed = ramp(t, 0.64, 0.7), from = CGPoint(x: 424, y: 100)
        let at = CGPoint(x: from.x + (places[2] - from.x) * go, y: from.y + (middle - from.y) * go)
        ForEach(0..<2) { n in icons[n].position(x: places[n], y: middle) }
        undernotch(t > 0.64 ? 3 : 4, lit: false)
        shelf(icons[3..<7], 1 - landed, without: t > 0.26 ? 4 : nil)
        if t > 0.26 {
            icons[4].padding(5).background(RoundedRectangle(cornerRadius: 7).fill(Look.panel).opacity(1 - landed))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(go > 0.7 ? Look.accent : .white.opacity(0.2), lineWidth: 1.5).opacity(1 - landed))
                .position(at)
        }
        pointer(x: t < 0.32 ? 300 + (from.x - 300) * ramp(t, 0.06, 0.22) : at.x, y: t < 0.32 ? 160 - 56 * ramp(t, 0.06, 0.22) : at.y + 5, down: t > 0.26 && t < 0.64)
    }

    // MARK: Parts

    private func shelf(_ icons: ArraySlice<Glyph>, _ shown: Double, without: Int? = nil) -> some View {
        HStack(spacing: 0) { ForEach(icons.indices, id: \.self) { n in icons[n].opacity(n == without ? 0 : 1).frame(width: 36, height: 34) } }
            .padding(5).background(RoundedRectangle(cornerRadius: 11).fill(Look.panel)).overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(.white.opacity(0.14)))
            .scaleEffect(0.9 + 0.1 * shown, anchor: .top).opacity(shown).position(x: 442, y: 100)
    }

    private func undernotch(_ count: Int, lit: Bool) -> some View {
        HStack(spacing: 3) { Image(systemName: lit ? "tray.and.arrow.down.fill" : "chevron.down.square"); Text("\(count)").monospacedDigit() }
            .font(.system(size: 14)).foregroundStyle(lit ? Look.accent : .white).position(x: button + 4, y: middle)
    }

    private func key(_ text: String, pressed: Bool) -> some View {
        Text(text).font(.system(size: 17, weight: .semibold)).padding(.horizontal, 14).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 9).fill(pressed ? AnyShapeStyle(.white) : AnyShapeStyle(Look.panel.opacity(0.75)))).foregroundStyle(pressed ? Look.panel : .white)
            .scaleEffect(pressed ? 0.95 : 1).position(x: notch, y: 145)
    }

    private func pointer(x: CGFloat, y: CGFloat, down: Bool) -> some View {
        Image(nsImage: NSCursor.arrow.image).scaleEffect(down ? 1.05 : 1.25, anchor: .topLeading)
            .background(alignment: .topLeading) { Circle().fill(.white.opacity(down ? 0.35 : 0)).frame(width: 26, height: 26).offset(x: -9, y: -9) }
            .position(x: x + 8, y: y + 10)
    }

    struct Glyph: View {
        var image: NSImage?, symbol = ""
        var body: some View {
            if let image { Image(nsImage: image).resizable().interpolation(.high).scaledToFit().frame(maxWidth: 26, maxHeight: 26).fixedSize(horizontal: false, vertical: true) }
            else { Image(systemName: symbol).font(.system(size: 14)) }
        }
    }

    private var icons: [Glyph] {
        let own = model.items.filter { !$0.isSystem }.compactMap { model.icons[$0.id] }.filter { $0.size.width <= 40 }.prefix(7).map { Glyph(image: $0) }
        let stock = ["cloud.fill", "cup.and.saucer.fill", "bolt.fill", "timer", "music.note", "lock.fill", "camera.fill"].map { Glyph(image: nil, symbol: $0) }
        return Array((own + stock).prefix(7))
    }

    /// From 0 to 1 between two moments, gently.
    private func ramp(_ t: Double, _ a: Double, _ b: Double) -> Double { let x = min(max((t - a) / (b - a), 0), 1); return x * x * (3 - 2 * x) }
}
