# Kosmonavt: notes (started 2026-12-14)

A possible window manager of our own, named after Spaceman ("Kosmonavt", pronounced *kas-ma-NAFT*).
**Decided 2026-12-14: we build it.** This file keeps the requirements, the hiccups that motivated it, and the
research; the design is `docs/superpowers/specs/2026-12-14-kosmonavt-design.md`.

## Principles: very opinionated 😄

1. **macOS Spaces are the workspaces.** No workspaces of its own, no parked or hidden windows.
2. **The mouse is a first-class citizen.** Throw a window anywhere and it does the right thing.
3. **Works out of the box.** Sensible defaults; settings only for what really differs between people (border
   look, shortcuts, floating apps, Tile/Free per screen). No layout zoo, no scripting.
4. **One app.** No helper chain (no skhd, JankyBorders, SketchyBar).
5. **Never gets in the way.** Never blocks input, one key pauses everything, nothing animates the real windows.
6. **Built for one person first.** If a feature isn't something I'd use every day, it goes in "Later" or nowhere.

## Decision rule

Sort each hiccup into one of two groups:

- **Design**: comes from how Spaceman works (parking windows, its own workspaces, freezes). Speaks for building.
- **Fixable**: a bug, a setting, one app misbehaving. Speaks for staying, plus an issue on
  [anomalyco/spaceman](https://github.com/anomalyco/spaceman), which releases often.

If design issues keep coming back after a week, build. If it's mostly fixable things, stay with Spaceman.

## Hiccups log (Spaceman, config with `per_display_workspaces = true`)

| Date | What happened | Group | Notes |
|---|---|---|---|
| 2026-12-14 | A window on another macOS Space disappears, then appears seconds after switching to that Space | Design | Spaceman "assumes one macOS Space per display" (its docs/limitations.md): it parks windows off-screen and holds ~0.7 s or more after each Space switch. Small nuisance, but it happens on every switch. |
| 2026-12-14 | Switching to a Space with one full-screen-sized window: it is halved, then a second later fills the screen again | Design | Same cause as the first entry: Spaceman assumes one Space per display, so on arrival it briefly lays out the window next to another Space's window, then corrects. Kosmonavt keeps a tree per Space and doesn't retile on arrival when nothing changed. |
| 2026-12-14 | Focus border: thick, bright blue, only on/off (`[labs] focus_border`) | Fixable (turn it off) | Requirement 5 asks for a configurable one. |
| 2026-12-14 | The menu bar icon shows Spaceman workspace numbers, useless when only macOS Spaces are used | Feature idea | See "Spaces and windows menu" below. |

## Requirements (from trying Spaceman, Amethyst and Lasso, 2026-12-13)

1. Automatic tiling on each screen. **No workspaces of its own**: macOS Spaces only (Stage Manager off).
2. Throw a window anywhere with the mouse and it tiles where it lands; alone on a screen, it fills the screen.
3. Drag to a screen edge to put the window on that side of the layout.
4. Keyboard: ⌃⌥←/→ move to the previous/next screen, ⌃⌥1/2/3 to screen *n*; the window joins that screen's
   layout, and leaves macOS full screen if it was in it.
5. A border around the focused window, **configurable and subtle by default**: colour (or the system accent
   colour), width, opacity, corner radius matching the window; off with one setting. Spaceman's (a Labs on/off
   feature, thick bright blue, no options) is "too much" (2026-12-14).
   - **⌃⌥B** turns the border on or off everywhere (short "Border on/off" label), remembered across restarts;
     also in the menu bar menu; the shortcut is changeable in the config.
6. Rules: some apps always float (MiniDeck, System Settings, Activity Monitor).
7. **Tiling on or off per screen** (2026-12-14): each screen is **Tile** or **Free**, remembered by display ID,
   switched from the menu bar or a shortcut. On a Free screen windows stay where and how big I put them; nothing
   touches them. Tile → Free: the window gets back its own size from before it was tiled. Free → Tile: it joins
   the layout. Later, maybe per screen *and* per Space.
   - **⌃⌥T** switches this screen (the focused window's, else the one under the pointer) between Tile and Free,
     with a short "Tile" / "Free" label. Turning Tile on tiles the windows there in their on-screen order (left
     to right, top to bottom); turning it off leaves them where they are.
   - **⌃⌥⇧T** pauses all tiling on every screen (also the emergency stop; handy during screen sharing).
   - Both changeable in the config.
8. **Spaces and windows menu** (menu bar): each screen, its Spaces, and their windows; clicking a window
   switches to its Space and brings it forward. App icons and titles only, **no window thumbnails** (see AltTab).

## Later (optional, down the road)

- **Layout editor** (2026-12-14): **⌃⌥E** opens an overlay of the focused screen's layout: each window as a tile
  (app icon and title) over a dimmed screen. Drag dividers to change ratios, drag a tile onto another to swap,
  split or merge tiles, maybe start from presets (halves, main and stack, quarters). Return applies (windows move
  once), Esc cancels. Later: save a layout per screen (e.g. "big monitor is always 60/40") for new windows to follow.
  Entirely our own drawing, so it can be animated smoothly.

## What we learned from the others

- **Spaceman (anomalyco, Rust, MIT):** throw-to-tile with the mouse felt right. Its workspaces park windows just
  past the screen corner, which clashes with macOS Spaces. Turning its permission off while it ran froze all
  input (pointer moved, nothing else); only a restart helped.
- **Amethyst (Swift, MIT):** tiles on macOS Spaces, but a mouse drop only tiles when it lands exactly on another
  window; nothing happens on an empty screen (issue #533). Moving to the next screen with keys often jumps back
  (#1215). Its default ⌥⇧ shortcuts didn't respond here; ⌃⌥ ones did. Its default throw-space-1..3 uses
  ⌃⌥⇧1..3, so binding throw-screen to the same keys silently fails. Rejected.
- **Lasso / Rectangle:** manual placement only, no automatic tiling.
- **AltTab:** finds windows on every Space, but window thumbnails with Screen Recording permission make
  WindowServer's memory grow (issue #4255, 1 GB to 80 GB+). Icons only is fine.

## Is there one that already does this? (survey 2026-12-14)

- **Manual placement only** (no automatic tiling): Moom, Loop, Swish, Magnet, Rectangle, BetterSnapTool, Lasso.
- **Own workspaces** (not wanted): AeroSpace, Spaceman, Rift (works with separate Spaces, has animations),
  OmniWM.
- **On native Spaces**, the real candidates:
  - Amethyst: tried, rejected (see below).
  - [Glide](https://github.com/tmandry/glide) (Rust, Apache-2.0, v0.2.19): tiling switched on per Space (⌥Z),
    animations, saved layouts. Missing: moving windows between screens (issue #82) and mouse drag (#181). Watch it.
  - [yabai](https://github.com/asmvik/yabai) (C, MIT, mature): with SIP on, tiling, mouse drop (swap or place
    beside), moving between screens and `layout float` per Space all work. Costs: config files and shell commands
    only, **skhd** for shortcuts (another keyboard permission), JankyBorders for a border,
    SketchyBar for a menu. Untested: does a drop onto an empty screen tile?
- **Verdict:** no single tool has the combination (native Spaces + throw-to-tile anywhere + ⌃⌥ screen moves +
  Tile/Free per screen + subtle border + windows menu, in one app).
- **yabai rejected without a trial (2026-12-14):** no menu bar icon or settings window, shortcuts need skhd or a
  Karabiner rule, border and menu are more separate tools. "Too much hassle" (principles 3 and 4).
- Remaining choice: **Spaceman as-is vs. building Kosmonavt.** Keep logging Spaceman hiccups; Glide is the one
  to keep an eye on (if issues #82 and #181 get fixed).

## Technical notes (if we build)

- **Swift**, same toolchain as MiniDeck (Command Line Tools, `build.sh`). Amethyst's code can be borrowed with
  credit (MIT); Spaceman's for ideas.
- Speed depends on Accessibility calls (each one is a round trip to another app's process), not on the language:
  few calls, cache, react to notifications, parallel per app.
- macOS lets no app move windows on a Space that isn't showing: changes there can only be applied when that Space
  is shown. Unlike Spaceman, nothing is parked, so windows are already in place on a switch.
- Which Space a window is on: a private window-server call (no SIP needed). Moving windows between Spaces would
  need SIP off: not needed, since there are no workspaces.
- Never block keyboard or mouse events (listen only), plus an emergency key that stops everything. Quit the app
  before changing its Accessibility permission.
- Accessibility permission is tied to the signature: ad-hoc builds lose it on every rebuild. On the dev Mac, a
  self-made signing certificate keeps it; for other Macs, realistically a Developer ID ($99/year).
- **Animations (2026-12-14):** real windows can only be stepped frame by frame through Accessibility, which is
  choppy (each resize makes the app redraw); yabai's smooth animations need SIP partly off; animating a window
  snapshot needs Screen Recording (WindowServer memory, as with AltTab). Plan: animate only what we draw
  ourselves (a **drop preview** outline that shows where a throw will land, a sliding focus border), maybe a short
  glide for moves without a resize, and place real windows instantly.
- A different idea, not chosen: trigger macOS's own tiling (Window › Move & Resize › Arrange…) through
  Accessibility, picking the arrangement by window count (1 = Fill, 2 = Left & Right, 3 = Left & Quarters,
  4 = Quarters). Only apps with a standard Window menu; at most four windows.

## Estimate (2026-12-13)

Core 2–3 sessions, mouse 2, border 1; then a long tail (apps that won't resize, tabs, dialogs, full screen, screens
plugged and unplugged, sleep) of 3–6+ sessions spread over weeks. About a week of evenings for daily use,
3–6 weeks to be as solid as MiniDeck.
