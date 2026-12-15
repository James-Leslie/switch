<img src="docs/icon.png" width="96" alt="">

# Switch

⌘-Tab that knows about windows, for macOS. It lives in the menu bar.

## Switch

<img src="docs/switching.gif" width="640" alt="Animation: holding Command and pressing Tab brings up a row of app icons. Tab moves to an app with three windows, drawn as a stack of three icons. The down arrow goes through its windows, bringing each to the front with a small preview of it under the icon, and letting go of Command stays with the one in front.">

Hold **⌘** and press **Tab**, as always. An app with several windows is a stack of icons:
**↓** and **↑** go through its windows, bringing each to the front as you go. Let go of
**⌘** to stay with the one in front.

**Tab** and **⇧Tab**, or **←** and **→**, move between apps. **Esc** cancels, and goes back
to the window you started from. A quick ⌘Tab still flips straight back to the app you were
in.

**Q** quits the selected app. With one of its windows showing in the preview, it closes
just that window.

A quiet line in the switcher's top right corner shows these keys as they apply to the app
selected.

## Install

Needs macOS 26 or later and the Command Line Tools (`xcode-select --install`).

    git clone https://github.com/James-Leslie/switch.git
    cd switch
    make install

Then allow Switch under **System Settings → Privacy & Security → Accessibility**, which is
what lets it see windows and bring them forward.

The first time a picture of a window is wanted, macOS asks whether Switch may record the
screen, which is what it takes. Without it windows are shown by title, with no picture;
everything else works the same.

## Good to know

- Switch never reads what you type. macOS tells it when one of its own shortcuts is
  pressed, and nothing else.
- Windows are only pictured to show them to you, in the switcher's preview, and the
  pictures are dropped straight after. Nothing is saved or sent anywhere.
- While it runs, Switch stands in for macOS's own ⌘-Tab, and hands it back when it quits.
  macOS has no official way to do that, so it uses an undocumented one. If Switch is ever
  force-quit, open it again or log out to get ⌘-Tab back.
- Only windows on the current desktop are listed. Choosing an app whose windows are on
  another desktop takes you there.
