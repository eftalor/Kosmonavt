# Kosmonavt

An opinionated tiling window manager for macOS, built for one person first.

- macOS Spaces are the workspaces: Kosmonavt adds none of its own.
- Windows tile automatically (split layout), and the mouse is first-class: drag a window onto another to place it.
- Move windows between screens with the keyboard; the target screen re-tiles.
- One app, no extra tools, works out of the box.

Status: early (0.1). See `docs/superpowers/specs/` for the design.

## Install (from source)

Needs the Command Line Tools. Run `scripts/make-cert.sh` once, then `./build.sh --install`.
Grant Kosmonavt permission in System Settings › Privacy & Security (Accessibility; on macOS 27 "Device Control and Data Access").
Turn on "Displays have separate Spaces" (Desktop & Dock).
