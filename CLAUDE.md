# Undernotch: notes for agents

iokig menu bar app (`com.iokig.undernotch`), Swift, AppKit windows with SwiftUI inside. Read SPEC.md first.

- `Sources/Core` is pure logic with tests in `Tests/`; `Sources/App` talks to macOS.
- `xcodegen` makes the project; `Undernotch.xcodeproj` is not committed.
- To see it work: `swiftc -o build/demo tools/demo-items.swift && build/demo 60 &`, then run the app
  binary from a terminal that has Accessibility and Screen Recording, with `--show shelf|strip|notch|finder|settings|welcome`
  (stays open) and `--press first|<name>`. `tools/gesture-test.swift` drives hover, scroll, hotkey and typing.
- Tools that read the bar are built with `tools/bar.swift`; `tools/button-test.swift` shows how.
- `tools/drag-test.swift` ⌘-drags its own icons onto the button and past the notch (it moves the pointer).
  Build with `PRODUCT_BUNDLE_IDENTIFIER=com.iokig.undernotch.dev` to keep test settings apart from the installed app.
- `tools/keys-test.swift` tries the shortcut, arrows, Return and Esc; `tools/out-test.swift` drags an icon out of a view.
- Let a drag finish before stopping the app or a test, or the menu bar stays stuck in it.
- `tools/welcome-test.swift` goes through the first start window and takes a picture of each step.
- `tools/button-test.swift` clicks the button and checks that its view stays open and closes.
- `tools/click-items.swift` prints how its icons were clicked; `tools/click-test.swift` clicks them through a view,
  left and right, and times it.
  Built with `-D COVER` the icons are like a Tauri app's.
- `open undernotch://…` starts the installed copy, so do not use it while testing another build.
- Quit the installed copy first: two dividers push each other's icons around.
- The repository is public. No keys, names of private apps or screenshots of a real menu bar.
- Pictures for iokig.com and the README show the iokig menu bar apps with their real icons and menus (`pictures/icons`,
  `pictures/menus`): `tools/views.sh` captures the views, `tools/pictures.swift` draws the pictures and clips.
- `Resources/iokig.json` is a copy of Pakyard's `catalog/lists/iokig.json`: copy it again before a release. A new Mac app also needs an
  `app-<id>` picture in the asset catalog.
- Release: raise `MARKETING_VERSION`, add a CHANGELOG section, `tools/release.sh`, then the steps it prints.
- Commits carry the user's name only.
