import AppKit
import ServiceManagement
import SwiftUI

@MainActor enum SettingsWindow {
    private static var window: NSWindow?
    static func show() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
            w.title = "Undernotch"; w.styleMask = [.titled, .closable]; w.isReleasedWhenClosed = false; w.center()
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in MainActor.assumeIsolated { Tidy.shared.arranging = false } }
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        Task { await Model.shared.refresh(full: true) }
    }
}

struct SettingsView: View {
    @ObservedObject var model = Model.shared
    @ObservedObject var divider = Tidy.shared
    @AppStorage("hide") var hide = false
    @AppStorage("keep") var keep = 4
    @AppStorage("button") var button = Surface.shelf.rawValue
    @AppStorage("hover") var hover = Surface.notch.rawValue
    @AppStorage("scroll") var scroll = true
    @AppStorage("hotkey") var hotkey = true
    @AppStorage("showCount") var showCount = true
    @AppStorage("freshen") var freshen = true
    @AppStorage("updateCheck") var updateCheck = true
    @AppStorage("shortcutView") var shortcutView = Surface.finder.rawValue
    @ObservedObject var updates = Updates.shared
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var problem: String?

    var body: some View {
        Form {
            if model.area == nil {
                Text("This Mac has no display with a notch turned on, so nothing is hidden behind one.")
            }
            Section("Permissions") {
                permission("Accessibility", "To find your menu bar icons and open their menus.", model.canPress) { Permissions.askPress() }
                permission("Screen Recording", "To show each item's real icon. Pictures never leave your Mac.", model.canCapture) { Permissions.askCapture() }
            }
            Section("Tidy the menu bar") {
                Toggle("Hide some icons", isOn: $hide).disabled(divider.busy || model.area == nil)
                if hide {
                    Stepper(value: Binding(get: { model.kept }, set: { n in keep = n; Task { await divider.place(keep: n) } }), in: 0...max(model.kept, reachable)) {
                        HStack { Text("Icons to keep showing"); Spacer(); if divider.busy { ProgressView().controlSize(.small) } else { Text("\(model.kept)").monospacedDigit() } }
                    }
                    .disabled(divider.busy || divider.arranging)
                    HStack {
                        Text(divider.arranging ? "Hold ⌘ and drag icons in the menu bar. Those left of the | will be hidden." : "To hide one icon, hold ⌘ and drop it on the Undernotch button. To bring one back, drag it out of the shelf or notch panel onto the menu bar.")
                            .font(.callout).foregroundStyle(.secondary)
                        Spacer()
                        Button(divider.arranging ? "Done" : "Choose icons…") { divider.arranging.toggle() }.disabled(divider.busy)
                    }
                }
            }
            Section("Reach hidden items") {
                Picker("Click the menu bar button", selection: $button) {
                    ForEach(Surface.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Picker("Point at the notch", selection: $hover) {
                    Text("Nothing").tag("none")
                    Text(Surface.notch.title).tag(Surface.notch.rawValue)
                    Text(Surface.shelf.title).tag(Surface.shelf.rawValue)
                }
                Toggle("Scroll on the menu bar for the scrolling strip", isOn: $scroll)
                Toggle("Open with a keyboard shortcut", isOn: $hotkey)
                if hotkey {
                    ShortcutField()
                    Picker("The shortcut opens", selection: $shortcutView) { ForEach(Surface.allCases) { Text($0.title).tag($0.rawValue) } }
                }
                Toggle("Show how many items are hidden", isOn: $showCount)
                Toggle(isOn: $freshen) {
                    Text("Keep pictures of hidden icons fresh")
                    Text("Opens the menu bar's « for a second when you pause, at most every 10 minutes.")
                }
            }
            Section("Names") {
                if model.items.isEmpty { Text(model.canPress ? "No menu bar items found" : "Allow Accessibility to see them here").foregroundStyle(.secondary) }
                ForEach(model.items.filter { !$0.isSystem }) { i in NameRow(item: i) }
                Text("Names appear in the notch panel and the finder.").font(.callout).foregroundStyle(.secondary)
            }
            Section("Updates") {
                Toggle(isOn: $updateCheck) {
                    Text("Check for updates automatically")
                    Text("Once a day, on GitHub. Nothing is downloaded.")
                }
                HStack {
                    Text(updates.available.map { "Version \($0) is available" } ?? "Version \(Updates.version)")
                    Spacer()
                    Button(updates.available == nil ? "Check Now" : "What's New…") { updates.check() }.disabled(updates.state == .checking)
                }
            }
            Section {
                Toggle("Open at login", isOn: $login).onChange(of: login) { _, on in
                    do { on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister(); problem = nil } catch { problem = error.localizedDescription; login = !on }
                }
                if let problem { Text(problem).foregroundStyle(.red) }
                Link("Undernotch by iokig", destination: URL(string: "https://iokig.com/undernotch")!)
            }
        }
        .formStyle(.grouped).frame(width: 500, height: 620)
        .onChange(of: hide) { _, on in _ = on; Task { await divider.update() } }
        .onChange(of: hotkey) { HotKey.update() }
        .onReceive(Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()) { _ in
            if model.canPress != Permissions.canPress || model.canCapture != Permissions.canCapture { Task { await model.refresh(full: true); await divider.start() } }
        }
    }

    private var reachable: Int { model.items.filter { !$0.isSystem }.count }

    func permission(_ title: String, _ why: String, _ on: Bool, ask: @escaping () -> Void) -> some View {
        HStack {
            VStack(alignment: .leading) { Text(title); Text(why).font(.callout).foregroundStyle(.secondary) }
            Spacer()
            if on { Label("On", systemImage: "checkmark.circle.fill").foregroundStyle(.green) } else { Button("Allow…", action: ask) }
        }
    }
}

struct NameRow: View {
    @ObservedObject var model = Model.shared
    let item: MenuItem
    @State private var text = ""
    var body: some View {
        HStack {
            ItemIcon(item: item, maxWidth: 80).frame(width: 90, height: 28)
                .background(RoundedRectangle(cornerRadius: 6).fill(Look.panel)).foregroundStyle(.white)
            TextField("Name", text: $text, prompt: Text(model.name(item))).labelsHidden()
                .onSubmit { model.rename(item, to: text) }
            if model.hidden.contains(where: { $0.id == item.id }) { Text("Hidden").font(.callout).foregroundStyle(.secondary) }
        }
    }
}
