# BUGS: work list

Source: a code review by Avihai (senior Swift reviewer), 2026-12-20.
Order of work: the first five (TOP5) first, one fix per commit, `swift run core-checks` and `scripts/b.sh` (zero warnings) after every fix.
No behaviour change beyond the fix itself. Marking: `[x]` + the commit's hash when an item is closed.

## TOP5 (first of all)

1. Retry the watcher of apps already running at launch (item 1).
2. Cancellation and a generation for retile (item 2).
3. `LayoutTree.insert` returns `Bool` + an invariant check (item 4).
4. Fewer IPC calls (items 22, 25–29).
5. Move the `TilingState` core out to `KosmonavtCore` + fuzz (item 30).

## Critical

- [x] `5a587e5` **1. An app already running at launch may never get an AX observer.**
  `AppWatcher.start()` returns `tryStart() ?? []` (`WindowTracker.swift:54`), and `WindowTracker.start()` doesn't try again (`:217`).
  The observer stays nil, `watch()` (`:111`) returns at once, and no event ever arrives. The path of an app launched later (`begin`, `:256`) does try again; the initial start doesn't.
  Fix: on failure, call `begin(w, pid:, attempt: 0)`; delete the `start()` that swallows the nil.
- [x] `7993ae0` **2. retile has no cancellation and no generation** (`Manager.swift:644-681`).
  The block sleeps up to 0.6 s for each window that refuses (`:662-666`), a work queue that piles up applies old frames, and `refusedTiles` (`:686`) runs after the tree has already changed. AX handling runs on the same queue (`WindowTracker.swift:156`).
  Fix: a `CancelFlag` per `SpaceKey` (`Mutex`), a generation counter, a guard on `refusedTiles`, and retries through `queue.asyncAfter` that read the frame again, instead of `usleep`.
- [x] `a47f33e` **3. `moveFocused` does a `usleep` of up to 3.8 s on the app's queue when leaving full screen** (`Manager.swift:434-435`).

## Medium

- [x] `3b5db94` **4. `LayoutTree.insert` fails silently** (`LayoutTree.swift:36-37`) when frames is `[:]`, and `Manager.place` (`:257-259`) records the window anyway: a managed window that isn't in the tree.
  The same in a drag with `.fill` (`DropZones.swift:56-58`, `DragController.swift:133`). A retile with empty frames does nothing and doesn't write to the log.
  Fix: `insert` returns `Bool`, `place` checks it and calls `noteFloat`, and `assertInvariants` in DEBUG.
  _Done: `insert` and `apply` return `Bool` and leave the tree unchanged when they fail. `place` floats the window ("no room on its screen"). A failed drop goes back to its tile, and `finishMove` moves the window as a floating one. A retile without frames writes to the log. `assertInvariants` (DEBUG) runs at the start of every retile. Checks added in `noRoomChecks`._
- [x] `7665290` **5. A leak in `floatNoted`** (`Manager.swift:131`). `appTerminated` (`:136-138`) doesn't clear `originalFrame`/`userFloated`/`floatNoted`.
- [x] `fb9ea20` **6. `AppWatcher.handle` doesn't check `stopped`** (`WindowTracker.swift:123`).
- [x] `d217322` **7. `spaceChanged` when `Screens.current()` is empty** (`Manager.swift:295-297`) deletes all the trees. Add a guard.
- [x] `50e0376` **8. A swap between screens puts only one ID in `inFlight`** (`DragController.swift:121-127,137`), so reconcile may evict the other window.
- [x] `a9ba272` **9. `currentKey` returns `space:0`** (`Manager.swift:174`), and that tree is never applied.

## Low

- [x] `75f05dc` **10. `update()`** (`:81`) doesn't reset `roomMade`/`selfMoved`.
- [x] `9c8389f` **11. The log is rotated only when opened** (`Log.swift:29-40`).
- [x] `fedf996` **12. The conversion from the pointer's position to AX coordinates is duplicated in 4 places.**

## Concurrency (no real data races found)

- [ ] **13. `AppWatcher` is marked `@unchecked Sendable`** (`WindowTracker.swift:34`). Make it an actor with a `DispatchSerialQueue` executor.
  _Skipped: a refactor that fixes no behaviour. Every `queue.async` call becomes an `await`, and the AX callback (C, on the main run loop) needs a bridge. There are design decisions here, and a mistake would show only while the app is running._
- [x] `7a71ba3` **14. `Collected`/`Lines` with `NSLock`**: move to `Mutex`/`OSAllocatedUnfairLock`.
- [ ] **15. `main.async` + `assumeIsolated` about 20 times**: a helper named `onMain`.
  _Skipped: a mechanical refactor that fixes nothing. Correctness fixes come first for now, and changing about 20 places makes the 0.8.1 diff bigger with no benefit to the user._
- [x] `8d075e2` **16. `Debug.swift:25-28`**: a variable captured in a `@Sendable` closure. Use `Once`.
- [ ] **17. swift-tools 6.0, language mode v6.**
  _Skipped: language mode 6 adds isolation checks at run time (a closure marked `@MainActor` that is called off main crashes). Callbacks from AX, NotificationCenter and CGS arrive on several threads, and a build can't check that. It needs a pass with the app running._
- [x] `66d1cd5` **18. Document why `AXWindow` is safe as `Sendable`.**

## AppKit / AX

- [x] `1de9d58` **19. `@_silgen_name`** (`Private.swift:8-15`) is an unsupported calling convention. Move to a C target.
- [x] `638e892` **20. `CFRunLoopAddSource` with `.defaultMode`** (`WindowTracker.swift:70`): replace with `.commonModes`.
- [x] `e5aff8c` **21. `AXWindow.attr`** (`AXWindow.swift:72-76`): check `CFGetTypeID`.
- [~] **22. `WindowInfo.init`** (`WindowTracker.swift:13-17`): 7–8 IPC calls per window. Use `AXUIElementCopyMultipleAttributeValues` and cut short by subrole.
  _Partial: cutting short by subrole was done in `7d1cc24`. A non-standard window saves 3 calls, and `fullScreen` is still read because `moveFocused` needs it._
  _Skipped: merging into `AXUIElementCopyMultipleAttributeValues`. The decoding depends on what each app returns (a `kAXValueAXErrorType` placeholder for a missing attribute, Java/Electron apps). Decoding the position or size wrongly disables all tiling, and build + core-checks can't check that. It needs checking with the app running, against several apps._
- [ ] **23. `AXWindow.focus`** (`:69`): call `activate` only on failure.
  _Skipped: `activate()` stays on purpose as a second try (the comment in `focus`): since macOS 14 an app that isn't active may be refused, and `AXFrontmost` doesn't always bring the app forward either, even when it returns `.success`. It needs checking with the app running (moving between screens, ⌃⌥Return) before giving it up._
- [ ] **24. `Border.show`**: skip the order (`Border.swift:50`).
  _Skipped: the order on a frame-only change is what puts the border back above the window after ⌃⌥Return (zoom moves the window and raises it in the same step, and the id doesn't change). Skipping it would leave the border under the window. It needs checking with the app running, or ordering only when the window order has changed._

## Performance

- [x] `18e6f28` **25. `placeKey`** (`Manager.swift:185`): a `displaySpaces` IPC call per window. Pass `spaces` as a parameter.
- [x] `01669d0` **26. `updateBorder` on every event** (`defer`, `:97`): cache `showingKeys`.
- [x] `7f0c95f` **27. `reconcile`**: 2 IPC calls per window (`:317-318`). Merge into a batch.
  _The existence check was merged into one call (`Private.existingWindows`). Each window's Spaces can't be merged: `CGSCopySpacesForWindows` with several windows returns the union of theirs. So they are read only for windows that still exist: N+1 calls instead of 2N._
- [x] `802843a` **28. `dragTick` at 30Hz** makes the IPC call of `currentKey` (`DragController.swift:75`). Fix it in `DragState`.
- [x] `d35d562` **29. The snapshots queue piles up** (`WindowTracker.swift:234`): a `snapshotPending` flag.

## Checks

- [~] `824ccad` **30.** The `Manager` state machine isn't checked. Missing:
  - the invariant `windows == keyOf == the union of the trees`;
  - checks for insert when there's no room, for `apply(.fill)` and for resize;
  - a seeded fuzz for `LayoutTree`;
  - a seam for AX/CGS.

  _Partial: the invariant is checked in `assertInvariants` (DEBUG, `3b5db94`), and insert without room and `apply(.fill)` in `noRoomChecks`. Added `layoutTreeFuzzChecks`: 40 seeds × 200 steps of insert/remove/swap/resize/makeRoom/flip/even splits, on big screens and on screens that are too small. After each step it checks that the tree holds exactly the right windows, and that tiles don't leave the area or overlap._
  _Skipped: moving `TilingState` out of `Manager` to `KosmonavtCore`, and a seam for AX/CGS. That is a refactor of the whole state machine, with design decisions in it (what moves to core, what the seam looks like). A wrong change there would show only while the app is running. It needs a decision and a manual check._

## Second review (2026-12-24, released in 0.8.2)

- [x] `8aa8505` **31. Pausing, switching to Free, deleting a tree and starting a drag didn't cancel a queued retile.** Added `cancelRetiles`. When a drag starts, only a retile that hasn't finished (`appsLeft`) runs again after the release.
- [x] `8aa8505` **32. A release onto a window that had closed just before left a dead ID in the tree.** `apply` and the swap between screens return false when the target window is no longer in the tree. Checks in `dropZoneChecks` (not for the swap between screens).
- [x] `8aa8505` **33. An unreadable `config.toml` lost the Free state.** `state.toml` is applied on the early exits of `ConfigFile.load()` too.

Left to check by hand with the app running:
- [ ] Pausing right after a window opens: the windows stop (one window already in motion may still move).
- [ ] Dragging while windows are being arranged: they stop, and arrange themselves after the release.
- [ ] A `config.toml` that isn't UTF-8, then a restart: a Free screen stays Free (back up the file first).

## Fix rounds 1 and 2 (2026-12-24, in one commit, for 0.8.3)

- [x] `72b50d4` **34. A failed AX notification registration wasn't tried again.** `watch` and `tryStart` check the registration's result. See item 42 too.
- [x] `72b50d4` **35. Splitting a narrow tile left the whole Space without frames.** `insert` and `insertAtScreenEdge` refuse when the result is smaller than 40 pt, including the gap.
- [x] `72b50d4` **36. Resizing from two sides on the same axis** moved one divider by old measurements. Now from the outer divider inwards.
- [x] `72b50d4` **37. Small fixes:** a stopped watcher doesn't report focus; a failed `existingWindows` call doesn't count as "all the windows closed"; a swap between screens doesn't depend on room to split; an app that became a regular app after its launch is managed; hardened runtime in `build.sh`.

## Round 3 (2026-12-24, for 0.8.3)

- [x] `4222602` **38. macOS tabs: a hidden tab's window left an empty tile.**
  Confirmed with Finder: the hidden tab is off screen, on no Space, and the app doesn't list it (`HiddenTab`). Clicking a tab sends `AXMainWindowChanged`, not a focus event.
  Fixed: half a second after a focus change or a new window, the visible tab gets the hidden one's tile (`settleTabs`, `takeTile`). `tabChecks`.
  Tested with Finder (2026-12-24): ⌘T, left, right, ⌘N, left, right. Every switch was logged `takes the tile`, with no empty area. See item 45 too.
- [x] `42756c2` **39. A quick throw of a window left it outside its tile.**
  The cause: in a short throw (up to 100 ms in the test) macOS sends the move event 10–20 ms after the release, and the button is already up.
  Fixed: `MousePress` (in Core) remembers the latest press, from a listen-only monitor. A button released up to 0.5 s before the event counts as a drag only if the press was on that window and the pointer moved at least 10 pt. `mousePressChecks`.
  Tested with Finder (2026-12-24): 10 throws of 12–60 ms and 12 of 60–450 ms all went back to the tile. Zoom with ⌥ + the green button, and a window that moved by itself after a click, didn't count as drags.
  Tested again without the log lines (`f4555c9`): 10 quick throws and 6 that imitate a hand (90–240 ms, accelerating, released in motion).
  Limit: a drag inside the window (selecting text, for example) and a window that moves by itself within 0.5 s of the release count as a throw, and the window goes back to its tile.
- [x] `55a4bf3` **40. `resize`, `makeRoom`, `flipSplit` and `resetRatios` (⌃⌥=) left a tile smaller than 40 pt.** They refuse and leave the tree as it was. `sliverChecks` and fuzz.
- [x] `55a4bf3` **41. A new window floated when the focused tile was narrow, even with room in the largest tile.** `insert` without a requested side tries the largest one too. `largestTileFallbackChecks`.
- [x] `55a4bf3` **42. A regression from 34:** a window with only some of its notifications registered wasn't in `known`, and its close event was thrown away. Now it's in `known` from the moment the close notification is registered. Not tested with the app running.
- [x] `55a4bf3` **43. The preview of a swap between screens showed half a tile,** and the release gave a whole one. A check in `dropZoneChecks`.
- [x] `2ef1616` **44. `Core.swift` held only a comment.** Deleted.
- [ ] **45. Known limit: ⌘-clicking a tab in a background window.** (Confirmed with Finder, 2026-12-24)
  The tab switches without any event, so there is no `takes the tile`, and the tree holds the hidden tab until the app's next focus change. In the test the visible window stayed in the right place, because tabs of the same window share a frame.

## After 0.8.3 (2026-12-25, for 0.8.4)

- [x] `80a9257` **46. Dragging a window to another screen counted as a resize, and the window went back to its old screen.**
  The cause: the window's size changed during the drag (macOS probably fits it to a lower screen), and any size change turned the drag into a resize.
  Fixed: a size change counts as a resize only if one edge (or the middle, with ⌥) stays put on each axis (`Geometry.isResize`). `resizeOrMoveChecks`.
  - [ ] To check by hand with two screens: dragging a tall window to a lower screen, and resizing from the left edge and from the top-left corner.

---

**Note (2026-12-20):** item 1 was built, passed `core-checks` and went in as `5a587e5`.
In the follow-up session only `swift build`, `swift run core-checks` and git were available. `scripts/b.sh` (the zero-warnings check) couldn't be run, so it has to be run by hand on every commit from here on.

**Note (2026-12-20, third session):** items 3, 5–12, 14, 16, 18–21 and 25–29 were fixed, and items 22 and 30 were partly fixed. Every fix was built (debug, and item 19 in release too) and passed `core-checks`. The build output had no warnings except `ld: search path ... not found` from the Command Line Tools environment. None of the fixes were tested with the app running. Before a release it's worth trying by hand: a Space switch, dragging between screens (including a swap), leaving full screen with ⌃⌥←/→, closing an app, and the x86_64 build in `build.sh` (item 19 added a C target).
