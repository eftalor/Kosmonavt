# Kosmonavt Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** An opinionated menu-bar tiling window manager for macOS on native Spaces, mouse first, built in phases
that are each usable on the dev Mac.

**Architecture:** A pure Swift library (`KosmonavtCore`: layout tree, drop zones, screen order, config) checked by a
small checks executable, and an AppKit menu-bar app (`Kosmonavt`) that tracks windows through Accessibility,
keeps one layout tree per (display UUID, Space ID), and applies frames. No event taps: Carbon hot keys and passive
`NSEvent` monitors.

**Tech Stack:** Swift 6.4 (Command Line Tools only), Swift Package Manager, AppKit, ApplicationServices (AX),
Carbon (hot keys), private `_AXUIElementGetWindow` and SkyLight/CGS Space calls.

**Spec:** `docs/superpowers/specs/2026-12-14-kosmonavt-design.md`

## Global Constraints

- macOS 26+; `platforms: [.macOS(.v26)]`; universal build (arm64 + x86_64) like MiniDeck's `build.sh`.
- Command Line Tools only: **no Swift Testing, no XCTest** (both fail to build here), no SwiftUI macros. Checks run
  with `swift run core-checks` (exit code 0 = all passed).
- Strict concurrency on, zero warnings (as MiniDeck).
- Bundle id `local.kosmonavt`, app `Kosmonavt.app`, `LSUIElement = true`.
- Signed with a local self-signed code-signing certificate named exactly `Kosmonavt Dev`.
- No `CGEvent` taps anywhere. Hot keys: Carbon `RegisterEventHotKey`. Mouse: `NSEvent.addGlobalMonitorForEvents`.
- Every AX element gets `AXUIElementSetMessagingTimeout(el, 0.5)`; AX calls never run on the main thread.
- Log `~/Library/Logs/Kosmonavt.log`, never window titles. Config `~/.config/kosmonavt/config.toml`.
- Defaults: gap 8 pt; split ratios clamped 0.15–0.85; drop zones: tile middle 40% = swap, outer 30% per side =
  split, 40 pt from screen edge = whole side; auto-float windows smaller than 400×300 pt on appearance; border
  accent colour, 70% opacity, 2 pt, radius 12 pt.
- Nothing is installed on other Macs in this plan.

## Review Focus

1. **A window that refuses its size** (minimum size, Calculator-like fixed apps): must not loop retiling or push
   others off-screen; it keeps its own size at its tile's origin. Check in Task 4 (`apply` called once per change).
2. **Displays plugged or unplugged while running:** trees of a gone display are dropped and its windows adopted by
   the screen they land on; no crash on a missing UUID. Check in Task 6.
3. **An app hanging** (`kill -STOP` on an app with managed windows): hot keys, pause and other apps keep working.
   Check in Task 4 and Task 12.
4. **Space switch while dragging or mid-retile:** no windows of two Spaces in one tree; frames are applied only to
   the visible Space. Check in Task 5.
5. **Accessibility permission revoked while running:** stop managing, menu says so, no hang (the Spaceman freeze).
   Check in Task 1 and Task 12.

---

## Phase 1: Core tiling and keyboard (the spike: usable on the dev Mac at the end)

### Task 1: Package, app shell, signing, permission, pause

**Files:**
- Create: `Package.swift`, `build.sh`, `scripts/make-cert.sh`, `Resources/Info.plist`,
  `Sources/Kosmonavt/main.swift`, `Sources/Kosmonavt/AppDelegate.swift`, `Sources/Kosmonavt/Log.swift`,
  `Sources/Kosmonavt/Permissions.swift`, `Sources/KosmonavtCore/Core.swift`, `Sources/core-checks/main.swift`,
  `README.md`, `CLAUDE.md`

**Interfaces:**
- Produces: `Log.info(_ s: String)`, `Log.error(_ s: String)`; `Permissions.isTrusted() -> Bool`,
  `Permissions.prompt()`; `AppDelegate.paused: Bool` (observable by other parts via
  `NotificationCenter` name `.kosmonavtPausedChanged`); `check(_ ok: Bool, _ name: String)` in core-checks
  (prints `FAIL name`, counts failures, `exit(1)` at end if any).

- [ ] **Step 1:** `Package.swift` with targets `KosmonavtCore` (library), `Kosmonavt` (executable, depends on Core),
  `core-checks` (executable, depends on Core), strict concurrency as in MiniDeck's `Package.swift`.
- [ ] **Step 2:** `scripts/make-cert.sh`: creates a self-signed code-signing identity `Kosmonavt Dev` in the login
  keychain if missing (openssl req with `extendedKeyUsage=codeSigning`, import with `security import -T
  /usr/bin/codesign`, trust for code signing). Run it once; `security find-identity -v -p codesigning` lists it.
- [ ] **Step 3:** `build.sh` modelled on MiniDeck's: builds both architectures, `lipo`, assembles
  `Kosmonavt.app` with `Resources/Info.plist` (`LSUIElement`, version from `VERSION` = `0.1`), signs with
  `codesign --force --options runtime -s "Kosmonavt Dev"`; `--install` copies to `/Applications`.
- [ ] **Step 4:** App shell: status item (SF Symbol `rectangle.split.2x2`, checked with
  `NSImage(systemSymbolName:accessibilityDescription:) != nil`, fallback text "K") with menu: Pause/Resume, About,
  Quit. If `!Permissions.isTrusted()`, menu shows "Grant Accessibility…" (calls `prompt()`), and a 2 s timer
  re-checks; nothing is managed until trusted, and managing stops when trust is lost. If "Displays have separate
  Spaces" is off (`com.apple.spaces` `spans-displays` = 1), the menu shows a warning line and nothing is managed.
- [ ] **Step 5:** Verify: `swift run core-checks` prints `0 failures`; `./build.sh --install && open
  /Applications/Kosmonavt.app` shows the icon; `codesign -dv /Applications/Kosmonavt.app` shows
  `Authority=Kosmonavt Dev`; rebuild + reinstall keeps the permission (System Settings still shows it on, and the
  menu doesn't show "Grant").
- [ ] **Step 6:** Write `CLAUDE.md` (build, sign, test, traps) and a short `README.md`. Commit.

### Task 2: Layout tree (pure)

**Files:**
- Create: `Sources/KosmonavtCore/LayoutTree.swift`
- Test: `Sources/core-checks/LayoutTreeChecks.swift` (called from `main.swift`)

**Interfaces:**
- Produces:
  ```swift
  public typealias WindowKey = UInt32            // CGWindowID
  public enum Side: Sendable { case left, right, top, bottom }
  public struct LayoutTree: Sendable, Equatable {
      public init()
      public var windows: [WindowKey] { get }    // in tree order
      public var isEmpty: Bool { get }
      public mutating func insert(_ w: WindowKey, splitting target: WindowKey?, side: Side?, area: CGRect)
      public mutating func insertAtScreenEdge(_ w: WindowKey, side: Side)
      public mutating func remove(_ w: WindowKey)
      public mutating func swap(_ a: WindowKey, _ b: WindowKey)
      public mutating func resetRatios()
      public mutating func resize(_ w: WindowKey, to newFrame: CGRect, area: CGRect, gap: CGFloat)
      public func frames(in area: CGRect, gap: CGFloat) -> [WindowKey: CGRect]
      public func largest(in area: CGRect) -> WindowKey?
      public func neighbor(of w: WindowKey, toward side: Side, area: CGRect) -> WindowKey?
  }
  ```
  Rules: `insert` into an empty tree makes the root. `target == nil` → split `largest(in:)`. `side == nil` → split
  along the target's longer side, new window on the right/bottom. Equal tiles: first in tree order wins.
  `resize` moves the nearest ancestor divider(s) on the edges that changed, clamped 0.15–0.85. `remove` promotes the
  sibling. Frames are rounded to whole points; gap applies between tiles and at the outer edge.

- [ ] **Step 1: Write the failing checks** (area `CGRect(x: 0, y: 0, width: 1000, height: 600)`, gap 0 unless said):
  - `one window fills`: frames == `[1: area]`.
  - `second window splits wide target left/right`: insert 2 (target nil) → `1: (0,0,500,600)`, `2: (500,0,500,600)`.
  - `third splits largest, tall tile top/bottom`: insert 3 → `2: (500,0,500,300)`, `3: (500,300,500,300)`.
  - `explicit side left`: tree [1], insert 2 splitting 1 side `.left` → `2: (0,0,500,600)`.
  - `screen edge takes whole side`: tree [1,2], `insertAtScreenEdge(3, .left)` → `3: (0,0,500,600)`, 1 and 2 share
    the right half.
  - `remove promotes sibling`: [1,2,3] remove 3 → 2 back to `(500,0,500,600)`.
  - `swap exchanges frames`.
  - `gap 8`: one window → `(8,8,984,584)`; two → `1: (8,8,488,584)`, `2: (504,8,488,584)`.
  - `resize clamps`: [1,2], resize 1 to width 950 → ratio 0.85 → 1 width 850.
  - `neighbor`: [1,2,3] → `neighbor(of: 3, toward: .top)` == 2; `neighbor(of: 1, toward: .top)` == nil.
- [ ] **Step 2:** `swift run core-checks` → FAILs (doesn't compile until types exist; add stubs to see FAIL lines).
- [ ] **Step 3:** Implement `LayoutTree` (indirect enum `Node { leaf(WindowKey), split(horizontal: Bool, ratio:
  CGFloat, Node, Node) }` inside the struct).
- [ ] **Step 4:** `swift run core-checks` → `0 failures`.
- [ ] **Step 5:** Commit.

### Task 3: Private APIs, AX window wrapper, screens

**Files:**
- Create: `Sources/Kosmonavt/Private.swift`, `Sources/Kosmonavt/AXWindow.swift`, `Sources/Kosmonavt/Screens.swift`,
  `Sources/KosmonavtCore/ScreenOrder.swift`; Test: `Sources/core-checks/ScreenOrderChecks.swift`

**Interfaces:**
- Produces:
  - `Private.windowID(of: AXUIElement) -> CGWindowID?` (`_AXUIElementGetWindow`),
    `Private.activeSpace(forDisplay uuid: String) -> UInt64?` and `Private.spaces(ofWindow: CGWindowID) -> [UInt64]`
    (via `CGSCopyManagedDisplaySpaces` / `CGSCopySpacesForWindows` declared with `@_silgen_name`).
  - `struct AXWindow: Sendable { let app: pid_t; let id: CGWindowID; let element: AXUIElement }` (`@unchecked
    Sendable`) with `frame() -> CGRect?`, `setFrame(_ r: CGRect)` (position, size, position again), `isStandard`,
    `isResizable`, `isMinimized`, `isFullScreen`, `setFullScreen(false)`, `focus()`; all with 0.5 s timeout.
  - `Screens.current() -> [ScreenInfo]` where `ScreenInfo { uuid: String; frame: CGRect; usable: CGRect }` in AX
    coordinates (top-left origin, y down).
  - Core: `ScreenOrder.leftToRight(_ s: [(id: String, frame: CGRect)]) -> [String]` (by `minX`, then `minY`),
    `ScreenOrder.next(from id: String, toward side: Side, in s: ...) -> String?` (nearest screen whose centre is
    on that side).
- [ ] **Step 1:** Checks: two screens side by side → order `[A, B]`; `next(from: A, toward: .right) == B`,
  `next(from: A, toward: .left) == nil`; built-in below-left of two externals → `.right` from built-in finds the
  nearest one to the right by centre.
- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement. **Step 4:** Run → `0 failures`.
- [ ] **Step 5:** Manual: a debug menu item "Log windows" lists, per screen UUID and active Space, the window IDs
  and app names (no titles) of standard windows. Matches what's on screen. Commit.

### Task 4: Window tracking and the manager

**Files:**
- Create: `Sources/Kosmonavt/WindowTracker.swift`, `Sources/Kosmonavt/Manager.swift`

**Interfaces:**
- Consumes: Task 2 `LayoutTree`, Task 3 `AXWindow`, `Screens`, `Private`.
- Produces:
  - `WindowTracker` (one `AXObserver` per running regular app; one serial `DispatchQueue` per app for AX calls)
    posting `TrackerEvent` to the manager on main: `.created(AXWindow)`, `.destroyed(CGWindowID)`,
    `.moved(CGWindowID)`, `.resized(CGWindowID)`, `.focused(CGWindowID)`, `.minimized(CGWindowID)`,
    `.appTerminated(pid_t)`.
  - `@MainActor final class Manager` with `trees: [SpaceKey: LayoutTree]` where `struct SpaceKey: Hashable {
    display: String; space: UInt64 }`, `func retile(_ key: SpaceKey)`, `func isManaged(_ id: CGWindowID) -> Bool`,
    `var gap: CGFloat = 8`, `var floatBundleIDs: Set<String>` (default `local.minideck`,
    `com.apple.systempreferences`, `com.apple.ActivityMonitor`).
  - Manageable = standard, resizable, not minimized, not full screen, app not floated, size ≥ 400×300 at first sight.
- [ ] **Step 1:** Implement tracking and the manager: on launch adopt all manageable windows on each screen's
  active Space (insert in on-screen order, left to right, top to bottom); new window → `insert(splitting: focused
  window if on same SpaceKey, else nil)`; destroyed/minimized → `remove`; then `retile` applies frames to that
  SpaceKey only, each app's windows on its own queue, skipping windows whose frame already matches (±1 pt).
- [ ] **Step 2:** A window whose frame differs after `setFrame` (refused size) is recorded as "fixed size" and not
  re-applied until the tree changes (Review Focus 1).
- [ ] **Step 3:** Manual: open 1, 2, 3, 4, 5 Finder windows → 1 fills, then halves, then the spec's
  split shapes, the fifth splits the largest tile; close them in turn → siblings grow back. Calculator (fixed size)
  stays its size without flicker. `kill -STOP` a TextEdit with a window, open/close Finder windows: still tiles;
  `kill -CONT` afterwards. Pause from the menu → nothing moves; Resume → retiles. Commit.

### Task 5: Spaces and focus

**Files:**
- Modify: `Sources/Kosmonavt/Manager.swift`; Create: `Sources/Kosmonavt/SpaceWatcher.swift`

**Interfaces:**
- Produces: `SpaceWatcher` posting `.spaceChanged` on `NSWorkspace.activeSpaceDidChangeNotification` and on screen
  parameter changes; `Manager.currentKey(for screen: String) -> SpaceKey`.
- [ ] **Step 1:** On a Space change, wait 0.3 s (settle), recompute active SpaceKeys; for a key never seen, adopt
  its windows; for a seen key, reconcile (remove windows gone, insert new ones) and retile. Frames are only applied
  to active SpaceKeys (Review Focus 4).
- [ ] **Step 2:** Manual: Space 1 with 2 windows, Space 2 with 3; switch with ⌃←/⌃→ and the Magic Mouse
  swipe: each Space keeps its layout, nothing disappears, no window of Space 1 tiles on Space 2. Commit.

### Task 6: Hot keys and moving between screens

**Files:**
- Create: `Sources/Kosmonavt/HotKeys.swift`; Modify: `Sources/Kosmonavt/Manager.swift`, `AppDelegate.swift`

**Interfaces:**
- Consumes: Task 3 `ScreenOrder`; Task 2 `neighbor`, `resetRatios`.
- Produces: `enum Action: String, CaseIterable { case moveLeft, moveRight, moveToScreen1, moveToScreen2,
  moveToScreen3, swapUp, swapDown, toggleScreenMode, pauseAll, toggleBorder, toggleFloat, evenSplits }`;
  `HotKeys.register(_ bindings: [Action: KeyCombo], handler: @MainActor (Action) -> Void)`;
  `struct KeyCombo: Sendable, Equatable { keyCode: UInt32; modifiers: UInt32 }` (Carbon values). Defaults from the
  spec's table (⌃⌥←/→, ⌃⌥1/2/3, ⌃⌥↑/↓, ⌃⌥T, ⌃⌥⇧T, ⌃⌥B, ⌃⌥F, ⌃⌥=).
- [ ] **Step 1:** `pauseAll` is handled first and never waits on AX (Review Focus 3).
- [ ] **Step 2:** Moves: remove from the source tree, full-screen windows `setFullScreen(false)` first (wait for
  it), insert into the target screen's active tree with `target: nil` (largest tile, or fill), retile both, focus the
  window. No screen in that direction → nothing. `toggleFloat` removes/inserts the focused window. `swapUp/Down` use
  `neighbor`. `evenSplits` → `resetRatios`. `toggleScreenMode` and `toggleBorder` are wired in Tasks 11 and 12 (log
  only until then).
- [ ] **Step 3:** Screen changes (plug/unplug): drop trees of displays that are gone, adopt their windows where
  they land; never crash on an unknown UUID (Review Focus 2). Manual: unplug and replug an external monitor with
  windows on it.
- [ ] **Step 4:** Manual with external screens: ⌃⌥→/← move between screens by physical position, into an
  empty screen (fills) and a busy one (splits largest); ⌃⌥1/2/3; a full-screen Safari moved with ⌃⌥→ leaves full
  screen and tiles. Commit, `VERSION` 0.1. **Phase 1 checkpoint: the user tries it for a day.**

## Phase 2: Mouse

### Task 7: Drop zones (pure)

**Files:**
- Create: `Sources/KosmonavtCore/DropZones.swift`; Test: `Sources/core-checks/DropZoneChecks.swift`

**Interfaces:**
- Consumes: `LayoutTree`, `Side`.
- Produces:
  ```swift
  public enum DropTarget: Sendable, Equatable { case swap(WindowKey), split(WindowKey, Side), screenEdge(Side), fill, free }
  public func dropTarget(at p: CGPoint, area: CGRect, tiles: [WindowKey: CGRect], dragged: WindowKey,
                         isFree: Bool, edgeBand: CGFloat = 40) -> DropTarget
  public func previewFrame(for t: DropTarget, tree: LayoutTree, dragged: WindowKey, area: CGRect, gap: CGFloat) -> CGRect?
  public func apply(_ t: DropTarget, to tree: inout LayoutTree, dragged: WindowKey, area: CGRect)
  ```
  Order: `isFree` → `.free`; tiles without `dragged` empty → `.fill`; within `edgeBand` of the area edge →
  `.screenEdge`; inside a tile: inner 40% (centre box 40% of width and height) → `.swap`, else the nearest side's
  outer 30% band → `.split(tile, side)`; a point in a gap → nearest tile by distance. `previewFrame` simulates
  `apply` on a copy (dragged removed first) and returns the dragged window's frame (`nil` for `.free`).
- [ ] **Step 1: Checks** (area 1000×600, tiles 1:(0,0,500,600), 2:(500,0,500,600), dragged 3):
  centre of 2 → `.swap(2)`; `(520, 300)` → `.split(2, .left)`; `(990, 300)` → `.screenEdge(.right)`; empty tiles →
  `.fill`; `isFree` → `.free`; `previewFrame(.split(2, .left))` == `(500,0,250,600)` at gap 0; dragging 1 itself
  over its own tile with only 1 and 2 present → `.swap(2)` never `.swap(1)`.
- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement. **Step 4:** Run → `0 failures`. **Step 5:** Commit.

### Task 8: Drag controller and preview

**Files:**
- Create: `Sources/Kosmonavt/DragController.swift`, `Sources/Kosmonavt/OverlayWindow.swift`

**Interfaces:**
- Consumes: Task 7; Task 4 `.moved`/`.resized` events.
- Produces: `OverlayWindow` (borderless, click-through, `.floating` level, all Spaces, no shadow) with
  `show(frame: CGRect, style: .preview)`, `hide()`, animated frame changes (0.12 s); reused by Task 12 for the
  border.
- [ ] **Step 1:** A drag = `.moved` events for a managed window while `NSEvent.pressedMouseButtons & 1 != 0`.
  Passive global monitors for `.leftMouseDragged`/`.leftMouseUp`/`.keyDown` (Esc) and `.flagsChanged`; while
  dragging, the manager doesn't retile anything (anti-goal). Float modifier: ⌥ held at release → float, no preview.
- [ ] **Step 2:** On drag move: compute `dropTarget` on the screen under the pointer, show `previewFrame`. On
  release: `apply`, remove from the source tree (if another SpaceKey), retile both. Esc → put the window back.
  `.free` → restore its pre-tiling size at the drop point.
- [ ] **Step 3:** A `.resized` by the user on a managed window (button down, not our own `setFrame`) → `resize` on
  its tree, retile the rest on release.
- [ ] **Step 4:** Manual: every drop zone on a busy screen, an empty screen, screen edges, Esc, ⌥-drop,
  resizing by an edge and by the divider between two windows; dragging Safari tabs out still works. Commit, `VERSION`
  0.2. **Phase 2 checkpoint: the user tries it for a day.**

## Phase 3: Modes, rules, config

### Task 9: Config (pure parser + file)

**Files:**
- Create: `Sources/KosmonavtCore/Config.swift`, `Sources/KosmonavtCore/TOMLLite.swift`,
  `Sources/Kosmonavt/ConfigFile.swift`; Test: `Sources/core-checks/ConfigChecks.swift`

**Interfaces:**
- Produces: `public struct Config: Sendable, Equatable { gap: CGFloat; border: BorderStyle; float: [String];
  shortcuts: [String: String]; screens: [String: ScreenMode] }`, `public enum ScreenMode: String { case tile, free }`,
  `public struct BorderStyle { enabled: Bool; color: String /* "accent" or "#RRGGBB" */; width, opacity, radius:
  CGFloat }`, `public static func parse(_ toml: String) throws(ConfigError) -> Config`,
  `public static let defaultFileText: String` (commented). `ConfigError` carries a line number and message.
  `TOMLLite` supports only: comments, `[table]` and `[a.b]` headers, `key = "string" | number | true/false |
  ["array", "of", "strings"]`, quoted keys.
  Shortcut strings: `"ctrl+alt+left"`, `"ctrl+alt+shift+t"` (names as in Spaceman's config; parsed in the app).
- [ ] **Step 1: Checks:** `parse(defaultFileText) == Config()`; `gap = 4` → `gap == 4`; `[border]\nenabled =
  false` → disabled; `float = ["com.foo"]`; `[screens]\n"UUID-1" = "free"`; a broken line `gap = ` → error with
  line 1; unknown keys are ignored (logged by the app).
- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement. **Step 4:** Run → `0 failures`.
- [ ] **Step 5:** `ConfigFile`: creates the file with `defaultFileText` if missing; menu "Open Config" (opens in
  TextEdit) and "Reload Config"; a parse error keeps the last good config and shows "Config error, line N" in the
  menu. App writes `screens` back when the user toggles a screen (rewrites only the `[screens]` table). Commit.

### Task 10: Tile / Free per screen and float rules

**Files:**
- Modify: `Manager.swift`, `AppDelegate.swift`, `DragController.swift`

- [ ] **Step 1:** `toggleScreenMode` (⌃⌥T) on "this screen" (focused window's, else under the pointer): Tile → Free
  leaves windows in place; Free → Tile tiles them in on-screen order. Short label "Tile" / "Free" (an
  `OverlayWindow` text style, 0.8 s). Saved by display UUID via the config.
- [ ] **Step 2:** Windows record their pre-tiling frame when first tiled; moving to a Free screen (keys or drop)
  restores that size (centred for keys, at the drop point for the mouse).
- [ ] **Step 3:** Float list from the config; `toggleFloat` (⌃⌥F) per window.
- [ ] **Step 4:** Menu: one entry per screen (name from `NSScreen.localizedName`) with Tile/Free check marks.
- [ ] **Step 5:** Manual: both modes, both directions, by keys and mouse; MiniDeck stays floating; the
  setting survives a relaunch and unplugging. Commit, `VERSION` 0.3.

## Phase 4: Border

### Task 11: Focus border

**Files:**
- Create: `Sources/Kosmonavt/Border.swift`; Modify: `Manager.swift`, `AppDelegate.swift`

- [ ] **Step 1:** One `OverlayWindow` in border style (stroked rounded rect, `BorderStyle` from the config,
  `NSColor.controlAccentColor` for `"accent"`), placed `width` pt outside the focused managed window's frame,
  following `.moved`/`.resized`/`.focused`, fading 0.15 s on focus changes, hidden while dragging and while paused,
  hidden for floating and full-screen windows.
- [ ] **Step 2:** ⌃⌥B toggles `border.enabled`, label "Border on/off", saved to the config; menu item too.
- [ ] **Step 3:** Manual: focus changes by click and keys, across screens, during a drag (hidden), with config
  colours `"#FF9500"` and `"accent"`; CPU stays near 0% while idle (Activity Monitor). Commit, `VERSION` 0.4.

## Phase 5: Hardening for daily use

### Task 12: Long-tail checklist

**Files:**
- Create: `docs/manual-checklist.md`; modify whatever the checklist breaks.

- [ ] **Step 1:** Write the checklist from the Review Focus plus: sleep/wake, lock/unlock, login with Kosmonavt at
  login (`SMAppService.mainApp`, menu item "Open at Login"), apps with tabs (Safari, Finder, Ghostty), sheets and
  dialogs, Electron apps, Word, apps launching with several windows, Mission Control open/close, a window dragged
  in Mission Control to another Space, minimise/unminimise, hide (⌘H)/unhide, permission revoked while running
  (quit first is the advice, but it must not hang), config typo.
- [ ] **Step 2:** Run the checklist; fix each failure with a check in `core-checks` where the logic is
  pure, otherwise a line in `CLAUDE.md` traps. Commit, `VERSION` 0.5. **Daily driver.**

## Later (separate plans)

Layout toggle per screen (split / main and stack / columns); Spaces and windows menu; layout editor (⌃⌥E); Tile/Free
per Space; restoring trees across restarts; Developer ID signing and notarization, then other Macs; GitHub repo
`eftalor/Kosmonavt` and a Homebrew cask.
