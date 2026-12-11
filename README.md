<img src="docs/icon.png" width="96" alt="">

# Switch

⌘-Tab that knows about windows, and Windows-style snapping, for macOS. It lives in the
menu bar.

## Switch

<img src="docs/switching.gif" width="640" alt="Animation: holding Command and pressing Tab brings up a row of app icons. Tab moves to an app with three windows, drawn as a stack of three icons. The down arrow goes through its windows, each shown in a small preview under the icon, and letting go of Command brings the one showing to the front.">

Hold **⌘** and press **Tab**, as always. An app with several windows is a stack of icons:
**↓** and **↑** go through its windows, showing each in a small preview. Let go of **⌘**
to go to the one showing.

**Tab** and **⇧Tab**, or **←** and **→**, move between apps, and **Esc** cancels. A quick
⌘Tab still flips straight back to the app you were in.

**Q** quits the selected app. With one of its windows showing in the preview, it closes
just that window.

## Snap

<img src="docs/snapping.gif" width="640" alt="Animation: Command and the left arrow snap a window to the left half of the screen, and Command and the right arrow put it back. The same again to the right half, and back. Then Command and the up arrow make it fill the screen, and the same keys put it back.">

**⌘←** snaps the front window to the left half of its screen, and **⌘→** to the right.
Snap it back the other way and it returns to where it was. Snap it the same way again and
it moves on to the next display.

**⌘↑** makes the window fill its screen, and **⌘↑** again puts it back.

These keys also move through text. To keep them for that, choose **⌃⌥←, ⌃⌥→ and ⌃⌥↑**
under **Snap Shortcuts** in Switch's menu.

## Install

Needs macOS 26 or later and the Command Line Tools (`xcode-select --install`).

    git clone https://github.com/James-Leslie/switch.git
    cd switch
    make install

Then allow Switch under **System Settings → Privacy & Security → Accessibility**, which is
what lets it see and move windows.

The first time a preview is wanted, macOS asks whether Switch may record the screen, which
is what a picture of a window takes. Without it the previews show each window's title
and no picture; everything else works the same.

## Good to know

- Switch never reads what you type. macOS tells it when one of its own shortcuts is
  pressed, and nothing else.
- A window is only pictured when you go through its app's windows, and the pictures are
  dropped when the switcher closes. Nothing is saved or sent anywhere.
- While it runs, Switch stands in for macOS's own ⌘-Tab, and hands it back when it quits.
  macOS has no official way to do that, so it uses an undocumented one. If Switch is ever
  force-quit, open it again or log out to get ⌘-Tab back.
- Only windows on the current desktop are listed. Choosing an app whose windows are on
  another desktop takes you there.
