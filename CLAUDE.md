# Kosmonavt: notes for working on it

Design: `docs/superpowers/specs/2026-12-14-kosmonavt-design.md`. Plan: `docs/superpowers/plans/2026-12-14-kosmonavt.md`.
Background, requirements, and the hiccups that motivated it: `NOTES.md`. User-facing docs: `README.md`.
Progress and every decision made while building (gitignored): `.superpowers/sdd/2026-12-14-kosmonavt/progress.md`.

## Build and test

- Swift Package Manager with the **Command Line Tools only** (no Xcode). Swift 5 mode plus StrictConcurrency;
  keep **zero warnings**. No SwiftUI macros (`@State`, `@Observable`): the macro plugin is missing.
- **XCTest and Swift Testing don't build** with only the Command Line Tools. Tests are the executable
  `core-checks` (plain `check`/`checkEqual`): `swift run core-checks` prints `N checks, M failures`, exits 1 on failure.
  Pure logic lives in `KosmonavtCore` so it can be checked there; the app target holds AX/AppKit code.
- `scripts/b.sh` is a quiet build wrapper (output in `.build-log`, prints errors/warnings and the tail).
- `./build.sh`: universal app, bundle id `local.kosmonavt`, `LSUIElement`, signed with the **"Kosmonavt Dev"**
  certificate. `--install` copies to `/Applications` (after `pkill -x Kosmonavt`). Minimum macOS 26 (the spec's).
- Releases are built on the Mac (no CI yet): `scripts/release.sh X.Y "notes"` (clean `main`; writes VERSION, builds,
  tags, pushes, uploads `Kosmonavt-X.Y.zip` and `Kosmonavt.zip`). Only when the user says to release.
- `release.sh` needs `gh` on the `PATH` (git signs in to GitHub through it too): check `gh auth status` first. If the push
  fails, the tag already exists locally, so don't rerun the script: run its last two lines (push, `gh release create`).
- Before a release, update `CHANGELOG.md` and the version in README › Status; the script only writes `VERSION`.
- Right after `pkill`, `open /Applications/Kosmonavt.app` sometimes fails with -600: wait 2 s and open again.

## Code map

- `KosmonavtCore` (pure, checked by `core-checks`): `LayoutTree` (split tree per Space: insert, remove, swap,
  resize, even splits, flip a split (⌃⌥R), frames with gaps, a zoomed window's frame, make room for a window bigger than its tile; areas too small for their tiles give no frames),
  `ScreenOrder` (screens left to right, by direction), `Action` (15 hot-key actions, their default keys, titles and ⌃⌥ symbols for the cheat sheet),
  `Geometry` (also `isResize`: is a dragged window being resized, or moved), `HiddenTab` (is a window behind a macOS tab), `MousePress` (was a window that moved after the release just
  thrown), `DropZones` (where a dragged window lands), `FilePanel` (an Open/Save panel by its
  Accessibility identifier), `Config` + `TOMLLite` (the settings file; shortcut strings; key collisions; border style).
- App: `Manager` (trees per `SpaceKey` = display UUID + Space ID, adoption, floating rules, reconcile after Space
  and screen changes, keyboard actions, zoom per Space (⌃⌥Return; ⌃⌥F is Float and stays so, the user's call),
  retile, the focus border), `Screens` (cached until the screens change), `Border` (solid on tiled, dashed on
  floating, hidden while a floating window moves), `Log` (one open handle; moved aside past 2 MB at launch), `WindowTracker` (an `AXObserver` and a serial queue per app; AX
  never runs on main; snapshots stop waiting for a hung app after 1 s), `SpaceWatcher`, `HotKeys` (Carbon
  `RegisterEventHotKey`, no event taps, so Kosmonavt can never block input), `Private` (CGS Space calls,
  `_AXUIElementGetWindow`), `AppDelegate` (menu, pause, Accessibility trust from the system's notification plus a 10 s timer, applying the
  config), `DragController` (mouse
  drags and resizes, polled at 30 Hz only while one lasts; nothing retiles during a drag; a listen-only mouse monitor
  keeps the latest press), `OverlayWindow` (drop
  preview, the Tile/Free label), `ShortcutsPanel` (⌃⌥H cheat sheet: a non-activating panel that takes the keyboard; Esc, ⌃⌥H or a click closes it),
  `ConfigFile` (`~/.config/kosmonavt/config.toml`, never written by the app;
  Tile/Free and ⌃⌥B go to the app-owned `state.toml`).
- Locking the screen can make sleeping displays report their Spaces gone, and apps list no windows while locked:
  `SpaceWatcher` holds changes while `CGSSessionScreenIsLocked` and re-checks everything 1 s after
  `com.apple.screenIsUnlocked`. (Before 0.3.1, a lock dropped every layout and nothing re-adopted the windows.)
- If windows snap back to other positions within a second, another window manager is running (Spaceman started
  at login once): `pgrep -lf -i spaceman`.

## App icon

- The user's artwork: `art/helmet-windows-logo.png` (windows in the visor, with the wordmark) and `art/helmet.png`
  (plain helmet). `scripts/make-icon.sh` makes `Resources/AppIcon.icns` (copied by `build.sh`): 128 px and up from
  the windows art (wordmark cropped by `scripts/crop-top.swift`), smaller sizes from the plain helmet, because the
  windows blur into a smudge there. `scripts/make-icon.swift` puts the ink on Apple's icon plate (824 px of 1024,
  continuous corners) and thickens lines at small sizes; macOS then shows it without the grey legacy tile.
- `docs/logo.png` (480 px, with wordmark) heads the README.
- Menu bar icon: `MenuBarIcon.swift` draws two closed outlines traced from `art/helmet.png` (the shell, 57 points,
  and the visor, 22 points; no windows inside, the user's choice) as an 18 pt template image; dimmed (`appearsDisabled`) while paused. Status items aren't
  in CGWindowList on macOS 27, so check changes by rendering the image enlarged, not by capturing the menu bar.

## Signing (why it matters)

- Accessibility permission (TCC) is tied to the signature. Ad-hoc signatures change every build, so the permission
  would be lost on each rebuild. Hence a stable self-signed identity made by `scripts/make-cert.sh`.
- OpenSSL 3+/4 writes PKCS12 that `security import` rejects ("MAC verification failed"): the script uses
  `-keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1`.
- First use of the key gives `errSecInternalComponent` from a non-GUI shell until someone clicks **Always Allow**
  in the keychain dialog (run `codesign` once at the Mac).
- Other Macs: real distribution needs Developer ID signing and notarization (not done yet).

## Traps

- **Never toggle a running window manager's Accessibility permission**: quit it first. Doing it with Spaceman froze
  input on another Mac.
- On macOS 27 the permission pane is "Device Control and Data Access".
- Kosmonavt requires "Displays have separate Spaces" (`com.apple.spaces spans-displays` = 0).
- Log: `~/Library/Logs/Kosmonavt.log`. It never contains window titles: keep it that way.
- A screen showing a full-screen app can't take a tiled window (it would land on that screen's hidden desktop):
  moves skip or refuse it, and Finder opens new windows on such a hidden desktop.
- **While the screen is locked, apps report no windows**: Kosmonavt adopts 0. Not a bug; test while unlocked.
- **A window moved to another screen** may be held to the old screen's height for a moment (TextEdit: 964
  instead of 1057): the size retry waits 0.1, 0.2, then 0.3 s before marking it fixed size.
- **Some apps have a minimum size bigger than their tile** (a mail app with three panes): the first refusal
  grows its tile to the size it kept (`makeRoom`, logged `make room`), the neighbours shrink; a second refusal
  (until the tree changes) marks it `fixed size`, so two windows with minimums can't make the layout bounce.
- **Some apps take a new size late** (an animation): read back at once, the old size made Kosmonavt mark windows
  `fixed size` after drops and resizes, and it stopped tiling them. `retile` now sets the frame again and waits
  0.1 s before deciding a window keeps its own size.
- **Open and Save panels are two windows** (the app's and the Open and Save Panel Service's, drawn over it). Tiling
  one breaks it (a stray glass rectangle). They're recognised by AppKit's `AXIdentifier` "open-panel"/"save-panel"
  (`FilePanel.isPanel`). Until 0.7 they were matched by position against the service's windows: that floated
  document windows, because a panel's frame is often a tile's and the service's window stays listed there after
  the panel closes.
- **Dropping a tree or pausing must call `cancelRetiles`**: queued frame changes and size retries (up to 0.6 s, longer in
  a hung app) otherwise keep moving windows. A drag start cancels only `unfinishedRetiles` and holds them until the
  drop; holding every Space would retile them all after each drag.
- **Each macOS tab is a window.** A hidden one is off screen, on no Space and not listed by its app. A tab click sends
  `AXMainWindowChanged`, not a focus event; `settleTabs` then gives the visible tab the hidden one's tile (logged `takes
  the tile`). ⌘-clicking a tab in a background window sends nothing (BUGS.md 45).
- **A quick throw's move event comes 10–20 ms after the release** (throws of about 100 ms or less), so the button is
  already up: `MousePress.thrown` decides. Such a window always goes back to its own tile.
- **A window's size can change while it's dragged to another screen** (a mail window ended 1049 pt high, its
  neighbour's tile 1067; probably macOS fitting it to the lower screen). Until 0.8.4 any size change made the drag a resize, and the drop was lost
  (log: `drag N begins`, then `resize N`, no `drop`). `Geometry.isResize` wants an edge, or the middle with ⌥, to stay
  put on each axis.
- New windows have an empty Space list for a moment, and their focus event arrives before they are known.
- **Main-thread cost per window event:** `Screens.current()` is cached (cleared on a screen-parameters change, an
  unlock, and when a screen change settles); read Spaces once per pass (`showingKeys()`, `Private.displaySpaces()`),
  not once per screen. Never call `CGWindowListCopyWindowInfo` per window (`filePanelFrames` once per pass).
- **App activation from Kosmonavt** (never the active app) can be refused since macOS 14: `AXWindow.focus()` sets the
  app's `AXFrontmost` through Accessibility first, then calls `activate()`.

## Testing by hand (the user's Macs are in use)

- The repo is public: committed files never name the user's machines or their setup. Say "the dev Mac" or
  "other Macs".

- Never act on windows you didn't create: no `close every window`. Close test windows one by one, by identity.
- Send a shortcut only after checking the intended app is frontmost (the user may be typing elsewhere).
- Status menu from System Events: `menu bar item 1 of menu bar 1` of process "Kosmonavt" (there is no menu bar 2).
- Shortcuts from System Events work: `key code 124 using {control down, option down}` (⌃⌥→), after the front-app
  check. TextEdit launched fresh may open its Open panel as its first window (a good panel test); File › New gives
  a plain document. Quit TextEdit afterwards if it wasn't running before.
- Scripted mouse and keys (`CGEvent`): post ⌘ down and up as events of their own and set `flags` on every mouse event.
  Otherwise ⌘ stays held system-wide, and clicks become ⌘-clicks that switch a tab without focusing its window.
- Test on an empty desktop added in Mission Control (it isn't in the Dock's Accessibility tree on macOS 27: click by
  position, after a screenshot), and remove it afterwards.
- Space and screen state is in the log (`spaces: showing [...] changed [...]`); window IDs and owners come from
  `CGWindowListCopyWindowInfo` (owner name and bounds only).
