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
**Screen Recording**, to show what each icon looks like. It uses the internet to ask GitHub whether there is a new
version, and for the list of other iokig apps on the last page of the first start guide.

## Use

The first start walks you through the permissions, the choices below, and hiding an icon and bringing it back. See it again
with **How Undernotch Works…** in the button's right-click menu.

| View | Open it by |
|---|---|
| **Shelf**: a row of the hidden icons | clicking the menu bar button |
| **Notch panel**: the notch grows into a grid with names | pointing at the notch |
| **Scrolling strip**: the menu bar itself, scrollable | scrolling on the menu bar |
| **Finder**: type a few letters, press Return | ⌃⌥Space, or a shortcut of your own |

Which view the button opens is set once, in Settings. Click an icon for its menu; right-click works too.
In a view opened by a click or the shortcut, arrow keys choose and Return opens. Esc closes any view.

To tidy the bar, turn on **Hide some icons** in Settings and pick how many stay. Or choose them by hand: hold ⌘
and drop an icon on the Undernotch button or an open view. To bring one back, drag it out of the shelf or the notch
panel onto the menu bar. **Choose icons…** in Settings shows
a | in the bar; drag icons to its right to bring them back.

`undernotch://shelf` (or `strip`, `notch`, `finder`, `settings`, `welcome`) works from Shortcuts and scripts.

Pictures of hidden icons can only be taken while the menu bar's « is open, so Undernotch opens it for a second when you
pause, at most every 10 minutes. Turn that off in Settings; **Refresh Icons** in the button's right-click menu does it now.

It needs a Mac with a notch and works on the built-in display. External displays are untested. macOS lists about 18
hidden icons at most, so with more than that some are missing from every view.

## Updates

Undernotch asks GitHub once a day for a newer release and then shows **Update Available** in the button's right-click
menu. Nothing is downloaded: a Homebrew copy gets the command to run (`brew update && brew upgrade --cask undernotch`),
others get the release page. The daily check can be turned off in Settings.

## Build

```sh
brew install xcodegen
xcodegen && xcodebuild -scheme Undernotch -derivedDataPath build/dd test
```

`SPEC.md` has the design and what was measured. `tools/release.sh` makes a release.
