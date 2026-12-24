# Changelog

## 0.8.2

Three fixes. No new features, no config changes.

### Fixes

- Pausing, switching a screen to Free, or starting a drag stops window moves that are still queued, instead of letting
  windows keep moving for a moment (longer when an app hangs).
- Dropping a window onto one that closed just before the release sends it back to its tile, instead of leaving an empty
  tile and losing track of the dragged window.
- When `config.toml` can't be read, Free screens and the saved border setting are kept.

## 0.8.1

Fixes from a code review (the work list is in BUGS.md). No new features, no config changes.

### Fixes

- An app that isn't ready for Accessibility when Kosmonavt starts is retried like a newly launched app, instead of
  never having its windows managed.
- Retiling a Space cancels an older retile of it that hasn't finished. Size retries wait on the app's queue instead of
  sleeping, and only the latest retile acts on windows that refused their size.
- When a screen has no tile left to split, a new window floats instead of being recorded as tiled without a tile. A drop
  that doesn't fit sends the window back to its tile.
- Moving a full-screen window to another screen (⌃⌥←/→) no longer holds up that app's window events for up to 3.8 s
  while it leaves full screen.
- Windows of an app that quit, and closed helper windows, are forgotten (their frame before tiling, floated by hand,
  float reason) instead of being kept forever.
- Accessibility events that arrive after an app's watcher stopped are dropped.
- A screen change during which macOS lists no screens for a moment keeps the layouts instead of dropping them all.
- Swapping two windows across screens keeps both of them tiled while they move (only the dragged one was protected).
- A screen whose current Space macOS doesn't report gets no layout, instead of one that was never applied.
- Pause and resume also reset tiles grown for big windows and Kosmonavt's record of windows it just moved.
- The log rotates when it grows past 2 MB while running, not only at launch.
- Window events arrive while a menu is open (Kosmonavt's own included), not only once it closes.
- Accessibility attributes read as windows, positions or sizes are checked to be what they claim, so an app that
  returns something else can't be misread.

### Faster

- Adopting many windows reads the Spaces of every display once, not once per window.
- Windows that aren't standard (popovers, sheets, tooltips) need three Accessibility calls fewer each.
- The focus border reads the showing Spaces once per Space switch or screen change, not on every window event.
- Checking which tiled windows still exist after a Space switch is one window server call for all of them.
- Dragging reads each screen's Space when the drag begins (and on a Space switch), not 30 times a second.
- A hung app no longer collects one queued window snapshot per Space switch.

### Internal

- The private window server and Accessibility calls are declared in a C target (`KosmonavtPrivate`) instead of
  through `@_silgen_name`.
- Thread-safe collectors use `Mutex`; small concurrency cleanups; `AXWindow`'s `Sendable` documented.
- Debug builds check that the layout trees match the managed windows; core-checks gained no-room cases and a seeded
  fuzz of the layout tree.
