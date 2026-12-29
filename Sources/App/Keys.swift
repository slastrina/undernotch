import AppKit
import Carbon.HIToolbox
import SwiftUI

/// The shortcut that opens a view from anywhere.
struct Shortcut: Equatable {
    var code: UInt32, mods: UInt32

    static var saved: Shortcut {
        get { Shortcut(code: UInt32(Prefs.d.integer(forKey: "shortcutKey")), mods: UInt32(Prefs.d.integer(forKey: "shortcutMods"))) }
        set { Prefs.d.set(Int(newValue.code), forKey: "shortcutKey"); Prefs.d.set(Int(newValue.mods), forKey: "shortcutMods") }
    }

    init(code: UInt32, mods: UInt32) { self.code = code; self.mods = mods }

    /// Nil for a key that is also typed: a letter needs ⌃, ⌥ or ⌘ with it.
    init?(_ e: NSEvent) {
        let f = e.modifierFlags
        code = UInt32(e.keyCode)
        mods = UInt32((f.contains(.control) ? controlKey : 0) | (f.contains(.option) ? optionKey : 0) | (f.contains(.shift) ? shiftKey : 0) | (f.contains(.command) ? cmdKey : 0))
        guard mods & UInt32(controlKey | optionKey | cmdKey) != 0 || Self.function[Int(code)] != nil else { return nil }
    }

    var text: String {
        [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")].filter { mods & UInt32($0.0) != 0 }.map(\.1).joined() + key
    }

    private static let function = [kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10",
                                   kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19"]
    private static let named = [kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_LeftArrow: "←", kVK_RightArrow: "→",
                                kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟"]

    private var key: String {
        if let n = Self.function[Int(code)] ?? Self.named[Int(code)] { return n }
        // What the key types on this keyboard layout.
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(), let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return "Key \(code)" }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        var dead: UInt32 = 0, length = 0, chars = [UniChar](repeating: 0, count: 4)
        _ = data.withUnsafeBytes {
            UCKeyTranslate($0.bindMemory(to: UCKeyboardLayout.self).baseAddress!, UInt16(code), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &length, &chars)
        }
        return length > 0 ? String(utf16CodeUnits: chars, count: length).uppercased() : "Key \(code)"
    }
}

enum HotKey {
    private static var ref: EventHotKeyRef?
    private static var installed = false

    /// False when the shortcut could not be had.
    @discardableResult static func update() -> Bool {
        stop()
        guard Prefs.d.bool(forKey: "hotkey") else { return true }
        if !installed {
            installed = true
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                DispatchQueue.main.async { Panels.shared.toggle(Prefs.shortcutView, byKey: true) }
                return noErr
            }, 1, &spec, nil, nil)
        }
        let s = Shortcut.saved
        return RegisterEventHotKey(s.code, s.mods, EventHotKeyID(signature: 0x554E4348, id: 1), GetApplicationEventTarget(), 0, &ref) == noErr
    }

    static func stop() { if let r = ref { UnregisterEventHotKey(r); ref = nil } }
}

/// A button that shows the shortcut, and takes the next one typed once clicked.
struct ShortcutField: View {
    @State private var now = Shortcut.saved
    @State private var monitor: Any?
    @State private var problem: String?
    var body: some View {
        HStack {
            Text("Shortcut")
            Spacer()
            if let problem { Text(problem).font(.callout).foregroundStyle(.red) }
            Button { monitor == nil ? listen() : end() } label: { Text(monitor == nil ? now.text : "Type a shortcut…").frame(minWidth: 110) }
                .accessibilityLabel(monitor == nil ? "Shortcut, \(now.text). Change" : "Type a shortcut, or Escape to cancel")
        }
        .onDisappear(perform: end)
    }
    private func listen() {
        problem = nil
        HotKey.stop()   // or the present one would open its view instead
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            if e.keyCode == UInt16(kVK_Escape) { end(); return nil }
            guard let s = Shortcut(e) else { problem = "Add ⌃, ⌥ or ⌘"; return nil }
            let old = Shortcut.saved
            Shortcut.saved = s
            if HotKey.update() { now = s; problem = nil } else { Shortcut.saved = old; problem = "\(s.text) is taken" }
            end()
            return nil
        }
    }
    private func end() {
        guard let m = monitor else { return }
        NSEvent.removeMonitor(m); monitor = nil
        HotKey.update()
    }
}
