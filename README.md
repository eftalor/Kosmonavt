<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/logo-dark.svg">
    <img src="docs/logo.svg" width="200" alt="Kosmonavt: a cosmonaut helmet with tiled windows in its visor">
  </picture>
</p>


<p align="center">
  <b>Windows tile the moment they open. No config file.</b><br>
  A dynamic tiling window manager for macOS that works with the Mac you already know: your own Spaces, your mouse.
</p>

<p align="center">
  <a href="https://github.com/eftalor/Kosmonavt/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/eftalor/Kosmonavt?label=release"></a>
  <img alt="macOS 26 or later" src="https://img.shields.io/badge/macOS-26%2B-blue">
  <img alt="Written in Swift" src="https://img.shields.io/badge/Swift-native-orange">
  <a href="LICENSE"><img alt="MIT licence" src="https://img.shields.io/badge/licence-MIT-green"></a>
</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#the-mouse">Mouse</a> ·
  <a href="#shortcuts">Shortcuts</a> ·
  <a href="#settings">Settings</a> ·
  <a href="#faq">FAQ</a>
</p>

---

<p align="center">
  <img src="docs/demo.gif" width="800" alt="Kosmonavt tiling a browser, a text note and a second browser window as they open, a calculator floating on top, then swapping two windows and zooming one with the keyboard">
</p>

Open a window and it takes its place next to the others. Drag it somewhere else and it lands where the preview
shows. Switch Space and each one keeps its own layout. Kosmonavt is opinionated: it does a few things, picks
sensible defaults, and stays out of the way.

> **The name.** *Kosmonavt* (космонавт) is Russian for cosmonaut: a traveller through space. This one moves your
> windows through macOS Spaces. Say it **kuhs-muh-NAHFT**, stress on the last syllable; the final "v" sounds like
> an "f".

## Why Kosmonavt

- **macOS Spaces are your workspaces.** No virtual desktops of its own, nothing new to learn. Mission Control,
  swipes and full screen work as before, and each Space keeps its own layout.
- **Dynamic tiling.** No layouts to pick or keys to press: a new window splits the focused tile, and when one
  closes the others close the gap. If two windows end up stacked when you'd rather have them side by side, ⌃⌥R
  flips their split.
- **The mouse is first-class.** Drag a window onto another and a preview shows where it will land: swap, split,
  half a screen or a whole one. Resize by an edge and the neighbours make room.
- **Several screens, one move.** Send a window to another screen with a key or a drag; that screen re-tiles.
- **Knows what not to tile.** Dialogs, Open and Save panels, and small or fixed-size windows float.
- **A quiet focus border** in your accent colour: solid on a tiled window, dashed on a floating one, hidden while
  it moves.
- **Tile or Free, per screen.** Leave one monitor alone and tile the other. One key pauses everything.
- **One app, nothing else.** No scripting tool, no SIP changes, no config needed to start.

## How it compares

|                       | Kosmonavt          | AeroSpace       | yabai                 | Amethyst          |
|-----------------------|--------------------|-----------------|-----------------------|-------------------|
| Workspaces            | macOS Spaces       | its own         | macOS Spaces          | macOS Spaces      |
| Arranging by mouse    | drag with preview  | basic           | basic                 | basic             |
| Layout                | dynamic splits     | i3-style tree   | BSP                   | xmonad-style sets |
| To get started        | nothing            | a config file   | config + hotkey tool  | preferences       |
| SIP turned off        | never              | never           | for some features     | never             |

They're great tools if you want keyboard-only tiling with deep configuration. Kosmonavt is for people who want
tiling to just happen and still reach for the mouse.

## Install

Needs **macOS 26** or later.

1. Install from Terminal. Kosmonavt isn't notarized yet, so a browser download gets quarantined and macOS refuses
   to open it.

   ```sh
   curl -sL https://github.com/eftalor/Kosmonavt/releases/latest/download/Kosmonavt.zip -o /tmp/Kosmonavt.zip \
     && ditto -x -k /tmp/Kosmonavt.zip /Applications && open /Applications/Kosmonavt.app
   ```

2. Allow it in **System Settings › Privacy & Security › Accessibility** (on macOS 27: "Device Control and Data
   Access").
3. Turn on **Displays have separate Spaces** in System Settings › Desktop & Dock.
4. Quit any other window manager.

Your windows tile. To start Kosmonavt when you log in, tick **Open at Login** in its menu. To update, quit it and
run the same command. All versions are on the [Releases](https://github.com/eftalor/Kosmonavt/releases) page.

> [!TIP]
> If anything ever feels wrong, **⌃⌥⇧T** pauses everything. Press it again to resume and re-tile.

## The mouse

Drag a tiled window: a translucent preview shows where it will land.

| Drop it…                                         | What happens                                   |
|--------------------------------------------------|------------------------------------------------|
| on the middle of another window                  | the two swap places                            |
| near one side of another window                  | that window halves; yours takes that side      |
| near the left, right or bottom edge of a screen  | it takes that whole side of the screen         |
| with the pointer pushed into the menu bar        | it takes the top half of the screen            |
| on an empty screen                               | it fills the screen                            |
| back on its own spot                             | nothing changes                                |

- Hold **⌥** as you let go to float it where you dropped it.
- **Esc** during a drag puts it back.
- Resize a tiled window by an edge, or by the divider between two windows: the others make room when you let go.

## Shortcuts

| Keys            | What it does                                                   |
|-----------------|----------------------------------------------------------------|
| ⌃⌥← / ⌃⌥→       | Move the focused window to the screen on the left / right      |
| ⌃⌥1 / 2 / 3     | Move it to screen 1, 2 or 3, counted from the left             |
| ⌃⌥↑ / ⌃⌥↓       | Swap it with the window above / below                          |
| ⌃⌥R             | Flip its split: side by side ↔ one above the other             |
| ⌃⌥F             | Float it (back to its own size, centred), or tile it again     |
| ⌃⌥Return        | Zoom: it fills its screen, or goes back to its tile            |
| ⌃⌥=             | Even out the splits on this screen                             |
| ⌃⌥T             | This screen: Tile ↔ Free                                       |
| ⌃⌥⇧T            | Pause or resume everything                                     |
| ⌃⌥B             | Focus border on or off                                         |
| ⌃⌥H             | Show every shortcut (also in the menu: Keyboard Shortcuts…)    |

A window moved to a busy screen splits its largest tile; on an empty screen it fills it. Screens showing a
full-screen app are skipped, and a full-screen window leaves full screen first. Every shortcut can be changed in
the settings.

## Tile or Free, per screen

Each screen is **Tile** (Kosmonavt arranges its windows) or **Free** (Kosmonavt leaves it alone). Switch the screen
you're on with ⌃⌥T, or click a screen in the menu, where each one shows its mode. A window moved to a Free screen
gets back the size it had before it was first tiled. The choice is remembered per monitor.

## Settings

Kosmonavt works without any settings. To change them, choose **Open Config** in the menu, edit the file, then
choose **Reload Config**. The file is `~/.config/kosmonavt/config.toml`, created with comments on first launch:

```toml
gap = 8                                  # space between windows, in points
float = ["com.apple.ActivityMonitor"]    # apps whose windows always float (bundle IDs)

[border]
enabled = true
color = "accent"                         # the system accent colour, or "#FF9500"
width = 2
opacity = 0.7
radius = 12
float = "dashed"                         # floating windows: "dashed", "solid" or "off"

[shortcuts]
move_left = "ctrl+alt+j"                 # change any shortcut; ⌃⌥H lists the keys in use
```

A mistake keeps the last working settings, and the menu shows the line to fix. Tile/Free and the border on/off are
saved by Kosmonavt in `state.toml`, next to the config.

## FAQ

**A window didn't tile.** It may float on purpose (a dialog, a small or fixed-size window, or an app on your float
list), or you floated it with ⌃⌥F or an ⌥-drop. Press ⌃⌥F to tile it again.

**Windows open untiled right after login.** Kosmonavt can only tile windows it can see, and at login some apps
restore their windows before Kosmonavt is up, or before Accessibility permission is granted. Give it a few seconds,
then press ⌃⌥⇧T twice (pause, resume) and everything re-tiles. If a window still floats, ⌃⌥F tiles it.

**An app is bigger than its tile.** Some apps have a minimum size (a mail app with three panes, for one). Kosmonavt
grows that window's tile to fit and shrinks its neighbours. If the screen can't fit everyone's minimum, it stops
after one try and leaves the window at its own size, so the layout never bounces. Fewer windows on that screen, or a
narrower pane layout in the app, gives it room.

**Where's the log?** `~/Library/Logs/Kosmonavt.log`. It never records window titles.

**How do I uninstall?** Quit Kosmonavt from its menu, delete `/Applications/Kosmonavt.app` and
`~/.config/kosmonavt`, and remove it from System Settings › Privacy & Security › Accessibility.

## Status

Early (0.8.1), and used every day. What changed in each version is in [CHANGELOG.md](CHANGELOG.md).
A menu of Spaces and windows comes in a later version. The design is in
`docs/superpowers/specs/`. Bugs and ideas are welcome in [Issues](https://github.com/eftalor/Kosmonavt/issues).

## Build from source

Needs the Command Line Tools (no Xcode). Run `scripts/make-cert.sh` once to make a local signing identity, so the
permission survives rebuilds. Then run `./build.sh --install`. `swift run core-checks` runs the checks, and
`scripts/release.sh X.Y "notes"` builds on the Mac and publishes a release.

## Licence

MIT. See [LICENSE](LICENSE).
