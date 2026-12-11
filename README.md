<img src="docs/icon.png" width="96" alt="">

# Switch

⌘-Tab that knows about windows, and Windows-style snapping, for macOS. It lives in the
menu bar.

## Switch

Hold **⌘** and press **Tab** as usual. Apps with more than one window show how many, and
the selected app's windows are listed under the row of apps:

- **Tab** / **⇧Tab** or **←** / **→** move between apps
- **↑** / **↓** move between the selected app's windows
- let go of **⌘** to switch to that window; **Esc** cancels

A quick ⌘Tab still flips straight back to the last app, without the panel appearing.
Minimised windows are listed too, and come back when chosen. You can also click an app or
a window.

## Snap

**⌘←** snaps the front window to the left half of its screen, **⌘→** to the right.

- Snap a window towards the other side and it goes back to the size and place it had.
- Snap it again towards the side it's already on and it moves to the next display.

⌘← and ⌘→ also move to the start and end of a line when typing. If you'd rather keep that,
choose **⌃⌥← and ⌃⌥→** under **Snap Shortcuts** in the menu.

## Install

Needs macOS 26 or later and the Command Line Tools (`xcode-select --install`).

    git clone https://github.com/James-Leslie/switch.git
    cd switch
    make install

Allow Switch under **System Settings → Privacy & Security → Accessibility**. Until you do,
macOS's own ⌘-Tab carries on as normal.

## Good to know

- Switch watches the keyboard only for the keys above. It keeps nothing and sends nothing
  anywhere; it never uses the network.
- macOS has no official way to replace ⌘-Tab, so Switch turns the built-in switcher off
  with an undocumented system call while it runs, and back on when it quits. If Switch is
  force-quit or crashes, ⌘-Tab does nothing until you open Switch again or log out.
- Only windows on the current desktop are listed. Choosing an app whose windows are on
  another desktop takes you there.
