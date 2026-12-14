# Kosmonavt: design

Date: 2026-12-14. Status: approved by the user (layout option A; "go ahead").
Background, research and the hiccups log are in `NOTES.md` at the repo root.

## Intent

An **opinionated tiling window manager for macOS**, built for one person first (the user), that keeps what
Spaceman got right (throw a window anywhere with the mouse and it tiles there) without Spaceman's own workspaces.
macOS Spaces stay the only workspaces. One app, works out of the box, never gets in the way.

Why: four tools were tried (Spaceman, Amethyst, Lasso, yabai considered). None combines native Spaces, mouse-first
tiling, keyboard moves between screens, Tile/Free per screen and a subtle border in one app.

Success: the user runs it daily on the dev Mac, then on their other Mac, instead of Spaceman, and stops noticing it.

## Goals

1. Automatic tiling on every screen's current Space, with a split layout (below).
2. Mouse first: drag a window anywhere, see where it will land, drop, it tiles there (any screen, empty or not).
3. Keyboard: move windows between screens, toggle modes, pause.
4. Tile or Free per screen.
5. A subtle, configurable focus border.
6. A menu bar icon with the switches; later a windows-by-Space list.

## Non-goals

- Workspaces of its own, hiding or parking windows, moving windows between Spaces.
- Animating real windows (only our own drawing animates).
- Scripting, a CLI or IPC; plugins.
- Mac App Store (private APIs rule it out).
- Layout choices other than split in the first version (see "Later").

## Anti-goals (a failure even if it works)

- Freezing or delaying keyboard or mouse input, ever.
- A window disappearing or ending up off-screen.
- Fighting the user: retiling while they drag or resize, or undoing a placement they just made.
- Noticeable CPU or memory use while idle; anything that grows WindowServer's memory (no window screenshots).

## Constraints

- macOS 26+ (both of the user's Macs run 27). Apple silicon first; universal build like MiniDeck is fine.
- Only the Command Line Tools on the dev Mac: Swift Package Manager, no Xcode. No SwiftUI macros (`@State`,
  `@Observable` don't compile); AppKit is the main UI toolkit here anyway.
- Needs Accessibility permission. Ad-hoc signatures lose it on every rebuild: sign dev builds with a local
  self-signed certificate ("Kosmonavt Dev") so the permission stays. Other Macs need a Developer ID; until then
  it isn't installed elsewhere.
- macOS doesn't let any app move windows on a Space that isn't showing.
- "Displays have separate Spaces" must be on (the default); Kosmonavt checks and says so if it's off.

## Approaches considered

- **Layout model** (user's choice: A).
  - **A. Split (binary tree per screen and Space):** each window splits a tile; where you drop decides which
    tile and which side. Flexible, matches the Spaceman feel, the only model where drop position has meaning.
  - B. Main and stack (Amethyst's Tall): predictable, but a drop only reorders.
  - C. Columns: good on wide monitors, cramped on a small built-in screen.
  - B and C may come later as a per-screen toggle (user's wish).
- **Language:** Swift (performance is bound by Accessibility round trips, not the language; native AppKit and AX;
  same toolchain as MiniDeck; Amethyst's MIT Swift code can be borrowed with credit). Rust was considered and
  rejected.
- **Base:** fresh code, borrowing pieces from Amethyst (MIT) and ideas from Spaceman (MIT); forking either was
  rejected (both are built around the wrong model).

## Behaviour

### Which windows are managed

- Standard windows (`AXStandardWindow` subrole) that are movable and resizable, on a Tile screen, not minimized,
  not in macOS full screen, not from an app on the float list.
- Everything else floats untouched: dialogs, sheets, panels, utility windows, non-resizable windows, windows
  smaller than 400×300 pt when they appear (builder's threshold, configurable later).
- Float list by default: MiniDeck (`local.minideck`), System Settings, Activity Monitor, plus user additions.
- A window can be floated or re-tiled by hand (shortcut below).

### The split layout (per screen and per Space)

- One window fills the screen's usable area (below the menu bar, beside the Dock), minus the outer gap.
- A new window splits a tile in two: the **focused** tile when it opens by itself (if the focused window is on
  the same screen; otherwise the largest tile there), or the tile it is dropped on. Direction: along the tile's longer side (wide tile → left/right, tall tile → top/bottom).
- When a window closes, its sibling takes its place.
- **Five or more windows:** a new window that isn't placed by a drop splits the **largest** tile, so nothing
  gets tiny.
- Gaps: 8 pt between tiles and at the screen edge (builder's default; configurable).
- Resizing a window by its edge moves the matching divider, resizing both neighbours; ratios are clamped to
  15–85%.
- A window that refuses a size (minimum size, fixed apps) keeps its own size at its tile's top-left; the tree
  stays as it is.
- The tree for each (screen, Space) is kept in memory while Kosmonavt runs. On a Space the user hasn't seen
  since launch, windows are adopted (tiled) when the Space is first shown.

### Mouse

- Kosmonavt notices a drag by watching a managed window move while the left button is down.
- While dragging, a translucent **drop preview** (our own window, animated) shows where it will land:
  - over the **middle** of another tile (inner 40%): **swap** with that window;
  - over the **edge band** of a tile (outer 30% on a side): **split** that tile, the window going to that side;
  - within 40 pt of the **screen edge**: take that **whole side** of the screen (the root is split);
  - over an **empty screen**: fill it;
  - over a **Free screen**: no preview; on drop the window gets back its own size from before it was tiled.
- On release the window snaps to the previewed spot. Esc during a drag cancels: the window goes back.
- Holding a modifier while dragging moves the window without tiling it (it floats). Builder's pick, but not ⌘:
  ⌘-drag already means "move a background window without activating it" in macOS.
- No retiling of anything else during a drag or resize.

### Keyboard (defaults; all changeable in the config)

| Keys | Action |
|---|---|
| ⌃⌥← / ⌃⌥→ | move the focused window to the screen on the left / right (by physical position); it splits that screen's largest tile, or fills an empty one |
| ⌃⌥1 / 2 / 3 | move the focused window to screen 1 / 2 / 3 (numbered left to right) |
| ⌃⌥↑ / ⌃⌥↓ | swap the focused window with its neighbour above / below; at the top or bottom, nothing |
| ⌃⌥T | this screen: Tile ↔ Free (short label "Tile" / "Free") |
| ⌃⌥⇧T | pause / resume everything (also the emergency stop) |
| ⌃⌥B | focus border on / off |
| ⌃⌥F | float / tile the focused window |
| ⌃⌥= | reset the split ratios on this screen to even |

- "This screen" means the focused window's screen, else the one under the pointer.
- A window in macOS full screen leaves full screen first when moved to another screen.
- No screen in that direction (or no screen with that number): nothing happens.
- Moving to a Free screen by keyboard: the window gets its own pre-tiling size, centred on that screen.
- Shortcuts are registered as global hot keys (Carbon `RegisterEventHotKey`): no keyboard event tap, no Input
  Monitoring permission.

### Tile and Free per screen

- Each screen is Tile (default) or Free, remembered by display UUID across restarts and unplugging.
- Tile → Free: windows stay where they are.
- Free → Tile: the windows there are tiled in their on-screen order (left to right, top to bottom).
- A window moved from a Tile screen to a Free screen gets back the size it had before it was first tiled.

### Focus border

- A click-through overlay window drawn around the focused managed window, following its moves and resizes.
- Default: the system accent colour at 70% opacity, 2 pt wide, corner radius matching macOS 26 windows
  (builder measures; about 12 pt), with a short fade when focus changes.
- Configurable: colour (or `accent`), width, opacity, radius, on/off. ⌃⌥B toggles it, remembered.

### Menu bar

- An icon (SF Symbol, checked to exist) with a menu: Pause/Resume, this screen Tile/Free (and one entry per
  screen), Border on/off, Open config, Reload config, About, Quit.
- Later: each screen, its Spaces, their windows (app icon and title); clicking switches to that window.

### Config

- `~/.config/kosmonavt/config.toml`, created with commented defaults on first launch; reloaded from the menu (live
  reload later).
- Keys: `gap`, `border.{enabled,color,width,opacity,radius}`, `float` (bundle IDs), `shortcuts.<action>`,
  `screens.<display UUID> = "tile" | "free"` (written by the app).
- An invalid file: keep the last good config and show the error in the menu and the log.

### Safety

- No event taps at all: hot keys via Carbon, mouse state via passive `NSEvent` global monitors.
- Accessibility calls run off the main thread with timeouts; a hung app never blocks Kosmonavt or input.
- ⌃⌥⇧T pause works even while Kosmonavt is busy (handled first on the main thread).
- If Accessibility permission is missing or revoked: stop managing, show it in the menu, never crash or hang.
- On quit or pause, nothing needs restoring (nothing is ever hidden).
- Log: `~/Library/Logs/Kosmonavt.log` (no window titles in the log).

## Technical notes for the builder

- Swift package, app bundle `Kosmonavt.app`, bundle id `local.kosmonavt`, `LSUIElement` (menu bar only). Build
  script modelled on MiniDeck's `build.sh`, signing with the local certificate.
- Window identity: `AXUIElement` plus its window number via the private `_AXUIElementGetWindow`.
- Spaces: private SkyLight/CGS calls (`CGSGetActiveSpace`, `CGSCopyManagedDisplaySpaces`, spaces of a window)
  to know each screen's current Space and to key trees by (display UUID, Space ID). No SIP changes.
- Changes: per-app `AXObserver` (window created, destroyed, moved, resized, focused, minimized), `NSWorkspace`
  notifications (app launch/quit, active Space change), screen configuration changes.
- One serial worker per app for AX calls; apply frames to several apps in parallel.
- Testing: the layout tree and drop-zone math are pure Swift with unit tests (`swift test`); window behaviour is
  tested by hand with a checklist per phase.

## Later (not in the first version)

- Layout toggle per screen: split, main and stack, columns.
- Spaces and windows menu (icons and titles, no thumbnails).
- Layout editor (⌃⌥E overlay; Return applies, Esc cancels); saved layouts per screen.
- Tile/Free per screen and Space.
- Restore trees across restarts.
- Developer ID signing and notarization (for other Macs), a Homebrew cask.

## Left to the builder

Exact thresholds (minimum window size, drop-zone bands, gap), the drag-float modifier, the menu bar symbol, the
TOML parser (a small SwiftPM dependency or a minimal parser for the subset used), and code structure.
