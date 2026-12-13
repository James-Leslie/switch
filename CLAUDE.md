# Switch

A menu bar window switcher and snapper for macOS, in Swift with AppKit. Keep the UI
simple, elegant and beautiful.

- **Switch:** ⌘Tab shows the apps, most recent first, much as macOS does. An app with
  several windows is drawn as a stack of its icon. Tab/⇧Tab and ←/→ move between apps;
  ↑/↓ go round the selected app's windows, with a small preview of each under the row.
  Letting go of ⌘ goes to the window, as do Return and a click; Esc cancels. Q quits the
  selected app, or closes the window being previewed. A quick ⌘Tab switches without the
  panel appearing.
- **Snap:** ⌃⌥← and ⌃⌥→ put the front window in half of its screen, the way Windows does:
  the other way puts it back, the same way again moves it to the next display. ⌃⌥↑ makes
  it fill its screen, and again puts it back. ⌘ can be chosen in place of ⌃⌥, in the menu.
- **Snap assist:** a window going into a half leaves the other half to offer: the rest of
  the windows are shown there as cards, to choose with the arrows and Return or a click.
  Esc, any other key or a click elsewhere turns it down. Nothing is offered if a window
  is already snapped there.
- **Presence:** menu bar only, starts at login. Needs the Accessibility permission. Screen
  Recording is optional: it puts pictures of windows in the preview and the snap assist.

`README.md` is the user guide: Switch and Snap, each with an animation, then install. Keep
it short and in step with behaviour. Its pictures show no real desktop.

## Build

Command Line Tools only; there is no Xcode project.

    make run       # build build/Switch.app and launch it
    make install   # build, copy to /Applications, launch
    make test      # run the tests
    make icon      # regenerate the app icon
    make pictures  # regenerate the README animations from the app's own code

To update the installed app after a change: `make test`, then `make install`. The build
signs with a keychain certificate named `Switch Signing` if there is one (Keychain Access →
Certificate Assistant → Create a Certificate…, of type Code Signing). Without it the app is
ad-hoc signed, and to macOS each build is a new app, so `make install` clears what the last
one was allowed and Switch asks again.

To try a build without granting it anything, run `build/Switch.app/Contents/MacOS/Switch`
from a terminal that has the Accessibility permission, which it inherits.

## Code

- `AppDelegate` – the menu bar menu, the permission check, quitting cleanly
- `StatusIcon` – the menu bar icon, drawn in code to stay sharp
- `Shortcuts` – the keys Switch holds and what each asks for; `SnapKeys`
- `HotKey` – one shortcut, registered with the system
- `NativeCommandTab` – macOS's own ⌘-Tab, turned off and on
- `Switcher` – `SwitcherSelection` (the app and window chosen) and the switcher's flow
- `SwitcherPanel` – the two glass panels: the row of apps (`SwitcherView`) and the window
  preview (`PreviewView`)
- `GlassPanel` – what every panel is made of, and `WindowCard`, a window's picture and title
- `Thumbnails` – pictures of windows; the Screen Recording permission
- `RecentApps` – the apps, most recently used first
- `Snapping` – where a snap sends a window (`Snapping`), and sending it there (`Snapper`)
- `SnapAssist` – offering the half beside a snapped window: the panel, its grid of cards
  (`SnapAssistView`) and moving round it (`GridSelection`)
- `Accessibility` – the permission, `AXUIElement` helpers, `AppWindow`
- `Scripts/pictures` – the README's animations: a made-up desktop (`Stage`) and the two
  stories played out on it (`Pictures`)

Settings are stored in the `com.jamesleslie.Switch` defaults.

## Deliberate

- **The keys are system hotkeys, not a keyboard tap.** macOS hides key presses from taps
  while a password field has the keyboard, which left ⌘Tab dead there. Hotkeys still
  arrive, need no permission, and mean Switch never sees any other key.
- **macOS's ⌘-Tab is off only while Switch holds its shortcuts**: `Shortcuts` turns it off
  on starting and back on on stopping, which happens on quit, on SIGTERM, SIGINT or SIGHUP,
  and if the permission is taken away (checked every 2 s). There is no public way to do
  it. The setting outlives the process, so a crash leaves ⌘-Tab off until Switch is opened
  again or the user logs out.
- **The switcher's other keys are held only while it is open.** Outside it, ⌘Tab and the
  three snap keys are all Switch takes from other apps. Inside it, ⌘Q and ⌘H are taken too, so
  that they can't quit or hide the app in front: ⌘Q is for what's selected, and ⌘H does
  nothing.
- **⌘Q only asks.** The app may stop to ask about unsaved changes, so it leaves the row
  when it has really quit, which `RecentApps` reports, and a closed window leaves when it
  is gone from its app's windows, which are looked at again for up to a second. Finder is
  never quit, as in macOS's own switcher.
- **Letting go of ⌘ is found by asking**, sixty times a second while the switcher is open:
  a hotkey doesn't report it. Switch tells macOS it is busy meanwhile, or App Nap lets
  those timers run seconds late.
- **Holding Tab doesn't repeat.** A hotkey fires once for each press.
- **A quick ⌘Tab asks one app for its windows.** Every app is only asked when the panel
  appears, 120 ms in.
- **Windows come from Accessibility, not the window server**, so their titles need no
  Screen Recording permission. Only windows on the current Space are listed.
- **Only pictures of windows need Screen Recording**, and Switch works without it. macOS
  is asked the first time one is wanted, not at launch. Pictures are taken on the
  first ↑ or ↓, of all of that app's windows at once (about 0.1 s), and dropped when the
  switcher closes.
- **A window's picture is asked for by its window server number**, which Accessibility
  only gives up through a private call, `_AXUIElementGetWindow`. Without it there is just
  no picture.
- **The preview is a second panel**, not part of the first, so the row of apps looks and
  stays the same whether or not a window is being chosen.
- **Apps are brought forward with Accessibility's "frontmost"** as well as `activate`,
  which macOS may ignore when asked by an app that isn't in front.
- **One hung app can't stall the switcher**: every Accessibility call gives up after
  0.25 s.
- **A snapped window is recognised by its frame, loosely**, not by remembering what was
  snapped, so it still counts after being nudged, or if its app rounds its size to whole
  lines. Only the frame from before snapping is kept, to go back to, and it is the same
  one however the window moves between halves and filling.
- **The snap keys are ⌃⌥ with the arrows**, as other Mac window tools have them. ⌘ with
  the arrows is how Windows has it, but takes the keys that move through text away from
  every app, so it is the choice and not the default.
- **Displays take turns in a ring**, left to right and then top to bottom, so snapping
  again always moves on to another display, even when they are one above the other, and
  from the last comes round to the first.
- **Full-screen and fixed-size windows don't snap.**
- **The snap assist takes the keyboard itself**, as a panel that can be typed into without
  Switch coming forward, and closes the moment it loses it. So it needs no shortcuts of
  its own, and can't be left open swallowing arrows. It shows as many windows as fit, at
  most four by three, most recent first; minimised and fixed-size windows aren't offered.
- **One copy at a time.** A second launch quits itself.
