# Undernotch

Reach the menu bar icons your MacBook's notch hides, and hide the ones you rarely need. Free, for macOS 27 or later.

![A shelf of hidden menu bar icons under the Undernotch button](pictures/shots/1-shelf.jpg)

## Install

```sh
brew tap slastrina/tap
brew trust --tap slastrina/tap
brew install --cask undernotch
```

Or download the disk image from the [latest release](https://github.com/slastrina/undernotch/releases/latest).
It is signed and notarized by Apple.

It asks for two permissions: **Accessibility**, to find your menu bar icons and open their menus, and
**Screen Recording**, to show what each icon looks like. It never connects to the internet.

## Use

| View | Open it by |
|---|---|
| **Shelf**: a row of the hidden icons | clicking the menu bar button |
| **Notch panel**: the notch grows into a grid with names | pointing at the notch |
| **Scrolling strip**: the menu bar itself, scrollable | scrolling on the menu bar |
| **Finder**: type a few letters, press Return | ⌃⌥Space |

Which view the button opens is set once, in Settings. Click an icon for its menu; right-click works too.

To tidy the bar, turn on **Hide some icons** in Settings and pick how many stay. Or choose them by hand: hold ⌘
and drop an icon on the Undernotch button, or drag it left past the notch. **Choose icons…** in Settings shows
a | in the bar; drag icons to its right to bring them back.

`undernotch://shelf` (or `strip`, `notch`, `finder`, `settings`) works from Shortcuts and scripts.

It needs a Mac with a notch and works on the built-in display. External displays are untested.

## Build

```sh
brew install xcodegen
xcodegen && xcodebuild -scheme Undernotch -derivedDataPath build/dd test
```

`SPEC.md` has the design and what was measured. `tools/release.sh` makes a release.
