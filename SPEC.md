# Undernotch: design

## What macOS 27 does (measured on a 16-inch MacBook Pro, macOS 27.3.1, 29 December 2026)

- One process, MenuBarAgent, draws the whole bar in one window. Items no longer have windows of their own, which is
  what Undernotch used on macOS 26. Version 1.0 needs macOS 27; the older code is in the history (340d365, c964334).
- Icons that do not fit go behind a « button. MenuBarAgent still lists them through Accessibility, all ending
  where the « ends, in their order from left to right. Reading the bar takes about 25 ms.
- **Pressing a hidden item there opens its own menu, beside the notch, while it stays hidden.** Asking the item's own
  app does not work: apps stop listing an item once it is hidden, and saved references to it fail.
- Each listed item belongs to its app's process, so its name is known.
- Apps made with Tauri cover their button with a view that sees real clicks only: a press answers "success" and nothing
  opens, in the same time as an icon that works. Their program contains the view's name, `TaoTrayTarget`, so those get a
  real click, the same way as a right-click below. Electron apps handle presses themselves.
- Right-clicks have no Accessibility action. Undernotch opens the «, sends a real right-click, and closes the « once the
  menu is gone.
- Pressing « lays the hidden items out left of the notch, over the app's menus, and it stays that way until pressed
  again. Items that would not fit there are not listed at all, so some 18 hidden icons is the most it can show.
- Capturing MenuBarAgent's window gives the bar on a clear background, and each icon is cut out of that. A hidden icon
  is drawn nowhere, so its picture is taken by opening the « for a moment, once for each new icon. The app's
  menus need about 0.7 s to fade out first. Later changes to a hidden icon do not show until the « opens again,
  so that is done anew once nobody has touched the Mac for 20 s: at most every 10 minutes, and once per pause.
- Icons go on sliding for some 0.6 s after macOS lists them in their new places. Pictures wait until the bar is still.
- During a ⌘-drag MenuBarAgent lists only the item being dragged. The layout from before the drag is used.
- In the App Sandbox every one of these calls fails, so there can be no App Store edition with these views.

## Hiding items by choice (`Tidy.swift`)

- Our own blank status item, the divider, is made so long that nothing left of it fits beside the notch.
  macOS then puts those items behind the «, where they look like any other overflow.
- It should be no longer than needed: a long divider takes room from the hidden items when the « opens, and macOS
  stops listing those that lose out. It starts 76 points short of the room and grows if an icon still shows.
  At half the display's width macOS drops the divider altogether.
- "Keep N icons" recreates the divider at different saved positions (`NSStatusItem Preferred Position …`) until N icons
  are right of it. macOS needs up to 0.75 s to place an item, with a pause on the way, and only a change of length
  puts it in its final place.
- macOS remembers the place of every autosave name, even after the app's settings are deleted. So each try gets
  a name that was never used before.
- Moving another app's item takes a real ⌘-drag with the pointer. So dropping an icon on our button makes Undernotch
  do a second, quick drag to the far side of the notch. That drag must end with a mouse event without ⌘, or
  macOS goes on believing the key is held.
- Showing one again is the same drag the other way: open the «, then drag it from left of the notch to where it was
  dropped, but never left of the first icon that shows, where a full bar would push it out again.
- If the app dies in the middle of a ⌘-drag, MenuBarAgent lists only the dragged item until a mouse-up arrives.
- Dragging an icon past the notch by hand hides it only sometimes, for a reason not found. The button always works.
- One app's items are told apart only by their order, so their ids change when they are moved.

## Views

- A view opens from what is already known; pictures are refreshed after it shows.
- Opened by a click or key it stays until the user closes it. Opened by the pointer, it goes when the pointer leaves.
- One opened by a click or key also takes the keyboard. One opened by the pointer does not, and sees only Esc.
- A closing view lets clicks through at once, since the click it was closed for may be meant for the bar below it.
- The strip is a picture over the real bar. macOS has no way to scroll the real one.

## First start (`Welcome.swift`)

- Five steps: permissions, how to open, hide an icon, bring one back, start at login. Shown until finished or closed (`welcomed`).
- The step is kept (`welcomeStep`), since macOS may restart the app once Screen Recording is allowed.
- The two tries are real: they count as done only when `Tidy` has seen the icon move. Every step can be skipped.
- The moving picture is drawn, with the user's own icons once there are pictures of them. Reduce Motion stops it.
- The last page shows iokig's other Mac apps from Pakyard's list (`catalog/lists/iokig.json` in its repository): the copy in
  `Resources` at once, then the present one from GitHub, asked for only when that page is opened.

## Updates (`Updates.swift`)

- As in Rattleboard: GitHub's `releases/latest`, 30 s after launch and then once a day. The request carries only the
  app's name and version. Nothing is downloaded. `UNDERNOTCH_FAKE_LATEST=9.9.9` shows the message without a release.

## Limits

- Only the notched display. With an external display attached it is untested.
- Icons that draw over their whole background keep it. One-colour dark icons are turned white.
