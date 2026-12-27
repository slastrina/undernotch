# Undernotch: design

## What macOS does (measured on a 16-inch MacBook Pro, macOS 26.6.2, 27 December 2026)

- Status items have windows on the status level, owned by Control Center. Items that do not fit keep their
  window, laid out further left, with "on screen" false. `CGWindowListCopyWindowInfo(.optionAll)` lists them.
- ScreenCaptureKit captures those undrawn windows with their live icon.
- Accessibility's press action on an undrawn item opens its real menu, at the item's own x position: under
  the notch or just left of it, never where our icon is. So the shelf hangs right under those positions.
- A mouse event posted to the owning process and addressed to the item's window also opens it.
- In the App Sandbox every Accessibility call to another app fails (cannotComplete), even with permission.
  The window list, capture and addressed mouse events all work.

## One code base, two editions

| | Direct (Developer ID) | App Store (sandboxed) |
|---|---|---|
| Finds items | window list | window list |
| Names | from the app, via Accessibility | "Item 3" until the user names it in Settings |
| Opens menus | Accessibility press, else mouse event | mouse event |

Names the user gives are kept with a 16×16 fingerprint of the icon, since window ids change at every launch.

## Limits

- macOS 27 is untested. It reportedly draws the whole bar as one window and adds its own « overflow button; if
  there are no item windows, Undernotch finds nothing.
- The strip is a picture over the real bar. macOS has no way to scroll the real one. Menus of hidden items
  opened from it appear by the notch.
- Icons that draw over their whole background keep it. One-colour dark icons are turned white.
- Nothing is listed while the menu bar is away in full screen.
- The mouse event uses one undocumented event field (0x33, the target window). See STORES.md.
