# Switch

A menu bar window switcher and snapper for macOS, in Swift with AppKit. Keep the UI
simple, elegant and beautiful.

- **Switch:** ⌘Tab shows the apps, most recent first. Apps with several windows carry a
  count, and the selected app's windows are listed underneath. Tab/⇧Tab and ←/→ move
  between apps, ↑/↓ between windows; letting go of ⌘ picks, Esc cancels. A quick ⌘Tab
  switches without showing the panel.
- **Snap:** ⌘← / ⌘→ snap the front window to half its screen, the way Windows does: the
  other way restores it, the same way again moves it to the next display. ⌃⌥← / ⌃⌥→ can
  be chosen instead, in the menu.
- **Presence:** menu bar only, starts at login. Needs the Accessibility permission, and
  nothing else.

`README.md` is the user guide: Switch, Snap, then install. Keep it short and in step with
behaviour.

## Build

Command Line Tools only; there is no Xcode project.

    make run       # build build/Switch.app and launch it
    make install   # build, copy to /Applications, launch (won't replace another app called Switch)
    make test      # run the tests
    make icon      # regenerate the app icon and docs/icon.png

`Switch --preview file.png` draws the switcher with made-up windows and quits, to check
its layout without the keyboard.

To update the installed app after a change: `make test`, then `make install`. The build
signs with a keychain certificate named `Switch Signing` if there is one (Keychain Access
→ Certificate Assistant → Create a Certificate…, type Code Signing). Without it the app is
ad-hoc signed, and each rebuild loses its Accessibility permission: remove Switch from the
list in System Settings and add it again.

## Code

- `AppDelegate` – the menu bar menu, the permission check, quitting cleanly
- `KeyboardTap` – the system-wide key tap; `verdict` decides which keys Switch takes and
  what they ask for
- `NativeCommandTab` – turning macOS's own ⌘-Tab off and on
- `RecentApps` – the apps, most recently used first
- `Switcher` – `SwitcherSelection` (the app and window chosen) and the switcher's flow
- `SwitcherPanel` – the glass panel and `SwitcherView`, which draws it
- `Snapping` – where a snap sends a window (`Snapping`) and doing it (`Snapper`)
- `Accessibility` – the permission, `AXUIElement` helpers, `AppWindow`

Settings are stored in the `com.jamesleslie.Switch` defaults.

## Deliberate

- **macOS's ⌘-Tab is off only while the tap runs.** It is turned off once the tap starts
  (so only with the permission) and back on when the tap stops: on quit, on SIGTERM,
  SIGINT or SIGHUP, and if the permission is taken away (checked every 2 s). The setting
  outlives the process, so a crash leaves it off until Switch is opened again (which
  either takes ⌘Tab over or, without the permission, hands it back) or the user logs out.
  A second copy quitting itself leaves it alone.
- **The tap only decides; the work happens on the next turn of the run loop**, so the tap
  always answers quickly. macOS turns off a tap that keeps the keyboard waiting, and Switch
  turns it back on.
- **Every key is swallowed while the switcher is open**, so ⌘-anything can't reach the app
  behind it. Letting go of ⌘ is passed on. But never without ⌘ held: if ⌘ going up was
  missed (the tap was off for a moment), the next key finishes the switch and goes
  through, so the keyboard can't be left dead. `KeyboardTap.verdict` is that decision, kept
  pure so the tests cover it.
- **One press, one snap.** A held snap key repeats, and a second snap the same way would
  carry the window on to the next display.
- **Windows come from Accessibility, not the window server**, so titles need no Screen
  Recording permission. Only windows on the current Space are listed.
- **Apps are brought forward with Accessibility's "frontmost"** as well as `activate`,
  which macOS may ignore when asked by an app that isn't in front.
- **One hung app can't stall the switcher**: every Accessibility call gives up after
  0.25 s.
- **A snapped window is recognised by its frame, loosely**, not by remembering what was
  snapped, so it still counts after being nudged, or if an app rounds its size to whole
  lines. Only the frame from before snapping is remembered, to restore.
- **One copy at a time.** A second launch quits itself.
