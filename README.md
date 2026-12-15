<p align="center"><img src="docs/logo.png" width="240" alt="Kosmonavt: a cosmonaut helmet with tiled windows in its visor"></p>

# Kosmonavt

An opinionated tiling window manager for macOS, built for one person first.

- macOS Spaces are the workspaces: Kosmonavt adds none of its own. Each desktop keeps its own layout.
- Windows tile automatically (split layout): a new window splits the focused tile.
- The mouse is first-class: drag a window onto another and it lands where the preview shows.
- Move windows between screens with the mouse or the keyboard; the target screen re-tiles.
- Small windows, dialogs and fixed-size apps float. One key pauses everything.
- One app, no extra tools, works out of the box.

Status: early (0.2). The settings file, Tile/Free per screen, the focus border and the menu of Spaces and windows
come in later versions. See `docs/superpowers/specs/` for the design.

## Mouse

Drag a tiled window: a translucent preview shows where it will land.

| Drop it… | What happens |
|---|---|
| on the middle of another window | the two swap places |
| near one side of another window | that window halves; yours takes that side |
| near the left, right or bottom edge of a screen | it takes that whole side of the screen |
| with the pointer pushed into the menu bar | it takes the top half of the screen |
| on an empty screen | it fills the screen |
| back on its own spot | nothing changes |

Hold ⌥ when you let go to float it where you dropped it. Esc during a drag puts it back. Resize a tiled window
by an edge or by the divider between two windows: the others make room when you let go.

## Shortcuts

| Keys | What it does |
|---|---|
| ⌃⌥← / ⌃⌥→ | Move the focused window to the screen on the left / right (skips screens showing a full-screen app) |
| ⌃⌥1 / 2 / 3 | Move it to screen 1, 2 or 3, counted from the left |
| ⌃⌥↑ / ⌃⌥↓ | Swap it with the window above / below |
| ⌃⌥F | Float it (back to its own size, centred), or tile it again |
| ⌃⌥= | Even out the splits on this screen |
| ⌃⌥⇧T | Pause or resume everything |
| ⌃⌥T, ⌃⌥B | Reserved: Tile/Free per screen and the focus border (later versions) |

A window moved to a busy screen splits its largest tile; on an empty screen it fills the screen. A full-screen
window leaves full screen first.

## Install

Needs macOS 26 or later. Kosmonavt isn't notarized yet, so install it from Terminal (a browser download gets
quarantined and macOS refuses to open it):

```sh
curl -sL https://github.com/eftalor/Kosmonavt/releases/latest/download/Kosmonavt.zip -o /tmp/Kosmonavt.zip \
  && ditto -x -k /tmp/Kosmonavt.zip /Applications && open /Applications/Kosmonavt.app
```

Then grant Kosmonavt permission in System Settings › Privacy & Security (Accessibility; on macOS 27 "Device
Control and Data Access"), and turn on "Displays have separate Spaces" (Desktop & Dock). Quit any other window
manager first. ⌃⌥⇧T pauses everything.

Releases: https://github.com/eftalor/Kosmonavt/releases

## Build from source

Needs the Command Line Tools. Run `scripts/make-cert.sh` once (a local signing identity, so the permission survives
rebuilds), then `./build.sh --install`. `scripts/release.sh X.Y "notes"` builds on the Mac and publishes a release.
