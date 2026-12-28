# Undernotch

Reach the menu bar items your MacBook's notch hides, and hide the ones you rarely need.

When the menu bar runs out of room, macOS 26 and earlier silently stops drawing the items
at the left end. They still run, but you cannot see or click them. Undernotch shows them and
opens their real menus, four ways:

| View | Open it by |
|---|---|
| **Shelf**: a row of the hidden icons under the notch | clicking the menu bar button |
| **Notch panel**: the notch grows into a grid with names | pointing at the notch |
| **Scrolling strip**: the menu bar itself, scrollable | scrolling on the menu bar |
| **Finder**: type a few letters, press Return | ⌃⌥Space |

Which view the button opens is set once, in Settings.

It can also tidy a bar that is not full. Turn on **Hide some icons** in Settings and pick how many stay, or
choose them by hand: hold ⌘ and drop an icon on the Undernotch button, or drag it left past the notch.
**Choose icons…** in Settings shows a | in the bar; drag icons to its right to bring them back.

Click an icon for its menu, right-click to pass on a right-click. An icon too far back to fit beside the notch
gets a Control-click instead, since macOS gives a right-click only to icons it draws. `undernotch://shelf` (or
`strip`, `notch`, `finder`, `settings`) works from Shortcuts and scripts.

Needs macOS 14 or later, a Mac with a notch, and two permissions: Accessibility (to open the
menus) and Screen Recording (to draw the icons).

## Build

```sh
brew install xcodegen
xcodegen && xcodebuild -scheme Undernotch -derivedDataPath build/dd test
```

`SPEC.md` has the design and what was measured; `STORES.md` covers releases.
