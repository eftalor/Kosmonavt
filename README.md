<p align="center"><img src="docs/logo.png" width="240" alt="Kosmonavt: a cosmonaut helmet with tiled windows in its visor"></p>

# Kosmonavt

An opinionated tiling window manager for macOS, built for one person first.

- macOS Spaces are the workspaces: Kosmonavt adds none of its own. Each desktop keeps its own layout.
- Windows tile automatically (split layout): a new window splits the focused tile.
- Move windows between screens with the keyboard; the target screen re-tiles.
- Small windows, dialogs and fixed-size apps float. One key pauses everything.
- One app, no extra tools, works out of the box.

Status: early (0.1, keyboard only). Dragging windows with the mouse, the focus border and the menu of Spaces and
windows come in later versions. See `docs/superpowers/specs/` for the design.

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
