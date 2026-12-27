# Undernotch: notes for agents

iokig menu bar app (`com.iokig.undernotch`), Swift, AppKit windows with SwiftUI inside. Read SPEC.md first.

- `Sources/Core` is pure logic with tests in `Tests/`; `Sources/App` talks to macOS.
- `xcodegen` makes the project; `Undernotch.xcodeproj` is not committed.
- To see it work: `swiftc -o build/demo tools/demo-items.swift && build/demo 60 &`, then run the app
  binary from a terminal that has Accessibility and Screen Recording, with `--show shelf|strip|notch|finder|settings`
  (stays open) and `--press first|<name>`. `tools/gesture-test.swift` drives hover, scroll, hotkey and typing.
- Always check the sandboxed build too: Accessibility calls to other apps fail there. SPEC.md says what replaces them.
- Commits carry the user's name only.
