# Undernotch: design

## What macOS does (measured on a 16-inch MacBook Pro, macOS 26.6.2, 27 December 2026)

- Status items have windows on the status level, owned by Control Center. Items that do not fit keep their
  window, laid out further left, with "on screen" false. `CGWindowListCopyWindowInfo(.optionAll)` lists them.
- ScreenCaptureKit captures those undrawn windows with their live icon.
- Accessibility's press action on an undrawn item opens its real menu, at the item's own x position: under
  the notch or just left of it, never where our icon is.
- A left mouse event posted to the owning process and addressed to the item's window also opens it, within
  milliseconds. This is what both editions use on macOS 26. Finding the item through Accessibility means asking
  every app, about 0.4 s when one does not answer, so that is only for macOS 14 and 15.
- A right-click never reaches an item that is not drawn (tried: posted to the owner, to the app, through the
  session, other event sources, a window location). It works as a real event on a drawn one. So Undernotch
  brings the item out beside the notch first, and sends a Control-click when there is no room for that.
- A view opens from what is already known. Pictures and names are refreshed after it shows.
- In the App Sandbox every Accessibility call to another app fails (cannotComplete), even with permission.
  The window list, capture and addressed mouse events all work.

## One code base, two editions

| | Direct (Developer ID) | App Store (sandboxed) |
|---|---|---|
| Finds items | window list | window list |
| Names | from the app, via Accessibility | "Item 3" until the user names it in Settings |
| Opens menus | mouse event (Accessibility press before macOS 26) | mouse event |

Names the user gives are kept with a 16×16 fingerprint of the icon, since window ids change at every launch.

## Hiding items by choice (`Tidy.swift`, measured 28 December 2026)

- Our own invisible status item, the divider, is stretched so everything left of it is laid out past the notch
  and not drawn. Those items look exactly like overflow, so every view works on them unchanged.
- **The divider must be wider than the room between the notch and Control Center.** At widths that could still
  fit there, macOS moves it to the right past other items; wider than that, it keeps its place in the order.
- Changing the length makes macOS sort it again by its saved position (`NSStatusItem Preferred Position …`),
  so the length only changes when it has to.
- "Keep N icons" recreates the divider at different saved positions until N items are right of it. Each try needs
  a new autosave name, because removing an item erases its saved position. macOS can pause for half a second in
  the middle of a move, so a try counts only after 0.6 s without change.
- After a ⌘-drag macOS keeps the parked items' positions as they were then, some 700 points further out. The
  search tries one item's width from where the divider is, then the usual place, then the parked one: one or two
  tries in practice.
- Moving another app's item takes a real ⌘-drag with the pointer. Events addressed to the item's window do nothing.
  So dropping an icon on our button makes Undernotch do a second, quick drag. This works in the sandbox too.
- A menu opens where its item is, and hidden items are parked far left. So while a view or a menu is open the
  divider shrinks until those items sit right behind the notch ("eased"), still not drawn. The divider's own left
  end must stay about 100 points clear of the notch, or macOS moves it past a neighbour: ends at 966 to 1016
  slipped, 1060 and up never did (notch ends at 956). A second blank item, the filler, covers that last stretch.
  It slips too, but only past the divider, which changes nothing. Items show beside the notch only for a
  right-click, or when one is more than 200 points left of the notch.
- An item dropped between divider and filler would sit in the wrong place, so the filler is then made again.
- A view opened by a click or key stays until the user closes it; one opened by the pointer goes when it leaves.

## Limits

- Hiding needs the notched display. With an external display attached it is untested: its menu bar may show a gap.

- macOS 27 is untested. It reportedly draws the whole bar as one window and adds its own « overflow button; if
  there are no item windows, Undernotch finds nothing.
- The strip is a picture over the real bar. macOS has no way to scroll the real one. Menus of hidden items
  opened from it appear by the notch.
- Icons that draw over their whole background keep it. One-colour dark icons are turned white.
- Nothing is listed while the menu bar is away in full screen.
- The mouse event uses one undocumented event field (0x33, the target window). See STORES.md.
