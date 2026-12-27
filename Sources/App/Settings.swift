import AppKit
import ServiceManagement
import SwiftUI

@MainActor enum SettingsWindow {
    private static var window: NSWindow?
    static func show() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
            w.title = "Undernotch"; w.styleMask = [.titled, .closable]; w.isReleasedWhenClosed = false; w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        Task { await Model.shared.refresh(full: true) }
    }
}

struct SettingsView: View {
    @ObservedObject var model = Model.shared
    @AppStorage("button") var button = Surface.shelf.rawValue
    @AppStorage("hover") var hover = Surface.notch.rawValue
    @AppStorage("scroll") var scroll = true
    @AppStorage("hotkey") var hotkey = true
    @AppStorage("showCount") var showCount = true
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var problem: String?

    var body: some View {
        Form {
            if model.area == nil {
                Text("This Mac has no display with a notch turned on, so nothing is hidden behind one.")
            }
            Section("Permissions") {
                permission("Accessibility", "To open an item's menu when you click it.", model.canPress) { Permissions.askPress() }
                permission("Screen Recording", "To show each item's real icon. Pictures never leave your Mac.", model.canCapture) { Permissions.askCapture() }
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
                Toggle("Press ⌃⌥Space for the finder", isOn: $hotkey)
                Toggle("Show how many items are hidden", isOn: $showCount)
            }
            Section("Names") {
                if model.items.isEmpty { Text("No menu bar items found").foregroundStyle(.secondary) }
                ForEach(model.items.filter { !$0.isSystem }) { i in NameRow(item: i) }
                Text("Names appear in the notch panel and the finder.").font(.callout).foregroundStyle(.secondary)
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
        .onChange(of: hotkey) { HotKey.update() }
        .onReceive(Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()) { _ in
            model.canPress = Permissions.canPress; model.canCapture = Permissions.canCapture
        }
    }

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
            if !item.isDrawn { Text("Behind notch").font(.callout).foregroundStyle(.secondary) }
        }
        .disabled(model.icons[item.id] == nil)
    }
}
