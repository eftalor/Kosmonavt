import AppKit
import KosmonavtCore

struct SpaceKey: Hashable, Sendable, CustomStringConvertible {
    let display: String
    let space: UInt64
    var description: String { "\(display.prefix(8))/\(space)" }
}

/// A window that didn't take its tile's size yet, during a retile's retries: its tile, and its frame when last read.
private struct SizeRetry: Sendable {
    let window: AXWindow
    let target: CGRect
    var after: CGRect
}

/// Keeps one layout tree per (screen, Space) and applies its frames. Everything here runs on main;
/// AX calls go to each app's queue.
@MainActor
final class Manager {
    var gap: CGFloat = 8
    var floatBundleIDs: Set<String> = ["local.minideck", "com.apple.systempreferences", "com.apple.ActivityMonitor"]
    static let minSize = CGSize(width: 400, height: 300)

    var trees: [SpaceKey: LayoutTree] = [:]
    var windows: [CGWindowID: AXWindow] = [:]       // managed windows
    var keyOf: [CGWindowID: SpaceKey] = [:]
    var fixedSize: Set<CGWindowID> = []             // refused their tile's size; not re-applied
    /// Tiles grown once for a window bigger than its tile (since the tree last changed): if it still doesn't fit,
    /// it's marked fixed size, so neighbours with minimums of their own can't make the layout bounce.
    var roomMade: Set<CGWindowID> = []
    private var needsApply: Set<SpaceKey> = []               // changed while hidden; applied when shown
    private var focused: CGWindowID?
    /// The frontmost app's focused window, tiled or floating: the one the border follows.
    private var front: CGWindowID?
    private var frontApp: pid_t?
    /// While a floating window moves, its border waits until it has been still for `settleDelay` (it can't keep up).
    private var settling: DispatchWorkItem?
    private static let settleDelay = 0.25
    /// `showingKeys()` for the border, which is updated after every window event: read again after a Space switch
    /// or screen change, or once it's older than `showingTTL` (in case one goes unannounced).
    private var showingCache: (keys: Set<SpaceKey>, until: Date)?
    private static let showingTTL = 0.5
    /// Floated by hand (⌃⌥F): never tiled automatically. Kept across pause.
    var userFloated: Set<CGWindowID> = []
    /// Each window's frame from before Kosmonavt first tiled it. Kept across pause.
    var originalFrame: [CGWindowID: CGRect] = [:]
    /// Windows being moved between screens: reconcile leaves them alone until the move has landed.
    var inFlight: Set<CGWindowID> = []
    /// The last reason logged for a floating window, so each reason is logged once.
    private var floatNoted: [CGWindowID: String] = [:]
    /// `floatNoted` is pruned of closed windows when it grows past this (see `noteFloat`).
    private var forgetAt = Manager.forgetAtLeast
    private static let forgetAtLeast = 256
    private(set) var running = false
    let border = Border()
    /// From the config; ⌃⌥B flips `enabled` and reports it through `onBorderToggled` to be saved.
    var borderStyle = Config().border { didSet { border.apply(borderStyle); updateBorder() } }
    var onBorderToggled: ((Bool) -> Void)?
    /// The drag or resize in progress (DragController.swift), its 30 Hz timer, and the drop preview.
    var drag: DragState?
    var dragTimer: Timer?
    /// When the last drag ended: events that arrived before it belong to it.
    var dragEnded = Date.distantPast
    /// The latest press of the left button, and the monitor that reports it (`watchMouse`).
    var press: MousePress?
    var mouseMonitor: Any?
    /// Windows with a `checkLeftOffTile` on its way.
    private var offTileChecks: Set<CGWindowID> = []
    let overlay = OverlayWindow()
    /// Windows we just moved ourselves: their move events aren't the user's drags.
    var selfMoved: [CGWindowID: Date] = [:]
    /// Tile or Free per screen (display UUID; missing = Tile), from the config. Changes are saved through
    /// `onScreenModesChanged`.
    private(set) var screenModes: [String: ScreenMode] = [:]
    var onScreenModesChanged: (([String: ScreenMode]) -> Void)?
    /// The zoomed window of a Space (⌃⌥Return): it fills the screen, the others keep their tiles behind it. Ends
    /// when pressed again, or when that Space's layout changes (a window added or dropped, it leaving).
    var zoomed: [SpaceKey: CGWindowID] = [:]
    /// Spaces whose retile waited for the drag to end.
    var heldRetiles: Set<SpaceKey> = []
    /// The latest retile per Space: a newer one cancels the older one's queued work, and only the latest one's
    /// refusals are acted on (they were measured against the current tree). `appsLeft`: apps still working on it.
    private var retiles: [SpaceKey: (generation: UInt64, cancel: CancelFlag, appsLeft: Int)] = [:]
    private var retileGeneration: UInt64 = 0
    /// Waits before asking a window again to take its tile's size (see `retile`).
    nonisolated private static let sizeRetryWaits: [Double] = [0.1, 0.2, 0.3]
    lazy var tracker = WindowTracker { [weak self] in self?.handle($0) }
    private var spaceWatcher: SpaceWatcher?
    private let isActive: () -> Bool

    init(isActive: @escaping () -> Bool) {
        self.isActive = isActive
        NotificationCenter.default.addObserver(forName: .kosmonavtPausedChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
    }

    /// Starts or stops managing to match pause, permission and the Spaces setting.
    func update() {
        let shouldRun = isActive()
        guard shouldRun != running else { return }
        running = shouldRun
        endDrag()
        heldRetiles = []
        cancelRetiles(Set(retiles.keys))
        trees = [:]; windows = [:]; keyOf = [:]; fixedSize = []; needsApply = []; focused = nil; front = nil; inFlight = []; floatNoted = [:]; zoomed = [:]
        roomMade = []; selfMoved = [:]
        showingCache = nil
        updateBorder()
        watchMouse(running)
        if running {
            Log.info("managing")
            tracker.start()
            if spaceWatcher == nil {
                spaceWatcher = SpaceWatcher(onSwitch: { [weak self] in
                    self?.showingCache = nil
                    self?.spacesSwitched()
                    self?.border.hide()
                }) { [weak self] in
                    self?.showingCache = nil
                    self?.spaceChanged(screensChanged: $0)
                }
            }
        } else {
            Log.info("not managing")
            tracker.stop()
        }
    }

    // MARK: - Events

    private func handle(_ ev: TrackerEvent) {
        guard running else { return }
        defer { updateBorder() }
        switch ev {
        case .existing(let all):
            // Adopt in on-screen order: left to right, then top to bottom.
            var touched: Set<SpaceKey> = []
            let spaces = Private.displaySpaces()
            for (w, info, bundle) in Self.onScreenOrder(all) {
                if let key = adopt(w, info, bundle, target: nil, spaces: spaces) { touched.insert(key) }
            }
            Log.info("adopted \(windows.count) windows on \(touched.count) screens")
            // Nothing reports focus until it changes: ask the frontmost app, so the border shows at once.
            if let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier { tracker.askFocus(pid) }
            for key in touched { retile(key) }
        case .created(let w, let info, let bundle):
            // Helper windows (popovers, tooltips) come and go all the time: logged once, by their float reason.
            if info.standard { Log.info("created \(w.id)") }
            guard windows[w.id] == nil else { return }
            if info.standard { settleTabs(w.app, w.id, "created") }
            let spaces = Private.displaySpaces()
            let key = placeKey(info, spaces: spaces)
            let target: CGWindowID? = key.flatMap { k in
                (trees[k]?.windows.count ?? 0) >= 4 ? nil : (focused.flatMap { keyOf[$0] == k ? $0 : nil })
            }
            if let k = adopt(w, info, bundle, target: target, spaces: spaces) {
                // New windows take focus before we hear they exist, but only in the app you're using.
                if Self.isFrontmost(w.app) { focused = w.id; front = w.id; frontApp = w.app }
                retile(k)
                // A panel's identifier may be set a moment after its window shows: look again.
                for delay in [0.3, 1.0] {
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                        MainActor.assumeIsolated { self?.releaseIfFilePanel(w.id) }
                    }
                }
            }
        case .destroyed(let id):
            remove(id)
            userFloated.remove(id); originalFrame[id] = nil
            if floatNoted[id] != "not a standard window" { floatNoted[id] = nil }
            if front == id { front = nil }
        case .minimized(let id):
            remove(id)
            if front == id { front = nil }
        case .appTerminated(let pid):
            removeAll(ofApp: pid)
            if frontApp == pid { front = nil }
            // Its windows' records (frame before tiling, floated by hand, float reason) once they're gone for good.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                MainActor.assumeIsolated { self?.forgetGoneWindows() }
            }
        case .appHidden(let pid):
            removeAll(ofApp: pid)
            if frontApp == pid { front = nil }
        case .appUnhidden:
            spaceChanged(screensChanged: false)   // reconcile adopts its windows again
        case .focused(let id, let pid):
            // Only the app you're using moves the focus; a floating window or none at all takes the border away.
            guard Self.isFrontmost(pid) else { return }
            front = id; frontApp = pid
            focused = id.flatMap { windows[$0] != nil ? $0 : nil }
            if let id { settleTabs(pid, id, "focused") }
        case .moved(let id, let heldAt):
            floatMoved(id)
            windowChanged(id, resized: false, heldAt: heldAt)
        case .resized(let id, let heldAt):
            floatMoved(id)
            windowChanged(id, resized: true, heldAt: heldAt)
        }
    }

    // MARK: - macOS tabs

    /// Each macOS tab is a window of its own. Once things settle after a window is focused or created: if one of its
    /// app's tiled windows on that Space is now behind a tab, the visible one takes its tile.
    private func settleTabs(_ pid: pid_t, _ id: CGWindowID, _ event: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let watcher = self.tracker.appWatcher(pid) else { return }
                let key = self.keyOf[id]
                let others = self.windows.values.filter {
                    $0.app == pid && $0.id != id && (key == nil || self.keyOf[$0.id] == key)
                }.map(\.id).sorted()
                guard !others.isEmpty else { return }
                let tiled = Set(self.windows.keys)
                watcher.queue.async {
                    let all = AXWindow.all(ofApp: pid)
                    let listed = Set(all.map(\.id))
                    func state(_ w: CGWindowID) -> String {
                        let screen = Private.isOnScreen(w).map { $0 ? "on-screen" : "off-screen" } ?? "gone"
                        return "\(w) \(screen) spaces=\(Private.spaces(ofWindow: w)) \(listed.contains(w) ? "listed" : "unlisted")"
                    }
                    Log.info("tabs? \(event) \(state(id)) \(key == nil ? "no tile" : "tiled"); also tiled: "
                             + others.map(state).joined(separator: ", ") + "; app lists \(listed.count)")
                    // Not listed itself (hidden again by now, or the app didn't answer): nothing to go by.
                    guard let visible = all.first(where: { $0.id == id }) else { return }
                    let hidden = others.filter {
                        HiddenTab.isHidden(onScreen: Private.isOnScreen($0), spaces: Private.spaces(ofWindow: $0),
                                           listed: listed.contains($0))
                    }
                    guard !hidden.isEmpty else { return }
                    // A tab switch can go unheard until the next window opens (⌘N): the visible tab is then the one
                    // without a tile, not the new window, so those come first.
                    let candidates = (all.filter { $0.id != id && !tiled.contains($0.id) && key != nil } + [visible])
                        .compactMap { w in WindowInfo(w).map { (w, $0) } }
                    let bundle = watcher.bundleID
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated { for old in hidden { self.tabSwitched(from: old, to: candidates, bundle) } }
                    }
                }
            }
        }
    }

    /// The tab `old` is hidden: the first of `candidates` that tiles on its Space takes its tile. If none does (they
    /// float, or are on another Space), the tile closes.
    private func tabSwitched(from old: CGWindowID, to candidates: [(AXWindow, WindowInfo)], _ bundle: String?) {
        guard running, let key = keyOf[old], !inFlight.contains(old) else { return }
        let next = candidates.first { w, info in
            if inFlight.contains(w.id) { return false }
            if let its = keyOf[w.id] { return its == key }
            return floatReason(w.id, info, app: w.app, bundle: bundle) == nil && placeKey(info) == key
                && Private.spaces(ofWindow: w.id) == [key.space]
        }
        guard let (w, info) = next else { remove(old); return }
        trees[key]?.takeTile(of: old, by: w.id)
        windows[old] = nil
        keyOf[old] = nil
        fixedSize.remove(old)
        windows[w.id] = w
        keyOf[w.id] = key
        if originalFrame[w.id] == nil { originalFrame[w.id] = originalFrame[old] ?? info.frame }
        floatNoted[w.id] = nil
        if zoomed[key] == old { zoomed[key] = w.id }
        if front == w.id || focused == old { focused = w.id }
        Log.info("tab \(w.id) takes the tile of \(old) on \(key)")
        retile(key)
        updateBorder()
    }

    // MARK: - Diagnostics (BUGS.md 39; it changes nothing)

    /// A move that wasn't taken for a drag (`why`): if the window is still off its tile once things settle, log it.
    func checkLeftOffTile(_ id: CGWindowID, _ why: String) {
        guard offTileChecks.insert(id).inserted else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.offTileChecks.remove(id)
                guard self.running, self.drag == nil, !self.fixedSize.contains(id), let key = self.keyOf[id],
                      self.showingKeys().contains(key), let screen = self.screen(key.display),
                      let tile = self.trees[key]?.frames(in: screen.usable, gap: self.gap, zoomed: self.zoomed[key])[id],
                      let now = Private.bounds(of: id), !Self.close(now, tile) else { return }
                Log.info("off its tile: \(id) at \(now), tile \(tile); its move wasn't a drag: \(why)")
            }
        }
    }

    private static func onScreenOrder(_ all: [(AXWindow, WindowInfo, String?)]) -> [(AXWindow, WindowInfo, String?)] {
        all.sorted { ($0.1.frame.minX, $0.1.frame.minY) < ($1.1.frame.minX, $1.1.frame.minY) }
    }

    static func isFrontmost(_ pid: pid_t) -> Bool {
        NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
    }

    /// The pointer in Accessibility coordinates (top-left origin of the primary screen).
    static func pointerAX() -> CGPoint {
        let m = NSEvent.mouseLocation
        return CGPoint(x: m.x, y: (NSScreen.screens.first?.frame.height ?? 0) - m.y)
    }

    func screen(_ uuid: String) -> ScreenInfo? { Screens.current().first { $0.uuid == uuid } }

    /// The screen's showing Space; nil when the window server doesn't say (a tree filed under a made-up Space would
    /// never be applied, since `retile` only applies a Space that's showing).
    func currentKey(for screen: String) -> SpaceKey? {
        Private.activeSpace(forDisplay: screen).map { SpaceKey(display: screen, space: $0) }
    }

    /// The showing Space of every screen, from one read of the window server (screens it says nothing about left out).
    func showingKeys(active: [String: UInt64] = Private.activeSpaces()) -> Set<SpaceKey> {
        Set(Screens.current().compactMap { s in active[s.uuid].map { SpaceKey(display: s.uuid, space: $0) } })
    }

    /// The screen and showing Space a window's frame is on; nil if that screen shows a full-screen app. `spaces` is
    /// read once by callers placing many windows (a window server call each time otherwise).
    private func placeKey(_ info: WindowInfo, spaces: Private.DisplaySpaces = Private.displaySpaces()) -> SpaceKey? {
        guard let screen = Screens.containing(info.frame, in: Screens.current()),
              let active = spaces.active[screen.uuid],
              !spaces.fullScreen.contains(screen.uuid) else { return nil }
        return SpaceKey(display: screen.uuid, space: active)
    }

    /// Why a window floats, or nil if it can be tiled. `byHand` (⌃⌥F): the float list and the size threshold
    /// don't apply, because the user asked.
    private func floatReason(_ id: CGWindowID, _ info: WindowInfo, app: pid_t, bundle: String?, byHand: Bool = false) -> String? {
        if !info.standard { return "not a standard window" }
        if info.filePanel { return "open or save panel" }
        if !info.resizable { return "not resizable" }
        if info.minimized { return "minimized" }
        if info.fullScreen { return "full screen" }
        if NSRunningApplication(processIdentifier: app)?.isHidden == true { return "app hidden" }
        if byHand { return nil }
        if userFloated.contains(id) { return "floated by hand" }
        if let bundle, floatBundleIDs.contains(bundle) { return "on the float list" }
        // "At first sight": a window tiled before is judged by the size it had then, not by its tile.
        let size = originalFrame[id]?.size ?? info.frame.size
        if size.width < Self.minSize.width || size.height < Self.minSize.height { return "small" }
        return nil
    }

    /// A tiled window that turned out to be an Open or Save panel: untile it and give it back its own frame.
    private func releaseIfFilePanel(_ id: CGWindowID) {
        guard running, let w = windows[id], let watcher = tracker.appWatcher(w.app) else { return }
        watcher.queue.async {
            guard w.isFilePanel else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { self.untilePanel(id) } }
        }
    }

    private func untilePanel(_ id: CGWindowID) {
        guard running, let w = windows[id] else { return }
        remove(id)
        noteFloat(id, "open or save panel")
        if let own = originalFrame[id], let watcher = tracker.appWatcher(w.app) {
            markSelfMoved([id])
            watcher.queue.async { w.setFrame(own) }
        }
        updateBorder()
    }

    /// Drops what's kept per window (across pause too) for windows the window server no longer has: an app that
    /// quit sends no destroyed event for them, and helper windows keep their float reason after they close.
    private func forgetGoneWindows() {
        let ids = Set(floatNoted.keys).union(originalFrame.keys).union(userFloated)
        guard !ids.isEmpty else { return }
        // None at all is as suspect as a failed read: keep everything rather than forget.
        guard let alive = Private.existingWindows(Array(ids)), !alive.isEmpty else { return }
        let before = ids.count
        floatNoted = floatNoted.filter { alive.contains($0.key) }
        originalFrame = originalFrame.filter { alive.contains($0.key) }
        userFloated.formIntersection(alive)
        Log.info("forgot \(before - ids.intersection(alive).count) closed windows")
    }

    func noteFloat(_ id: CGWindowID, _ why: String) {
        guard floatNoted[id] != why else { return }
        floatNoted[id] = why
        Log.info("float \(id): \(why)")
        // Helper windows of an app that keeps running pile up here: drop the closed ones now and then.
        if floatNoted.count > forgetAt {
            forgetGoneWindows()
            forgetAt = max(Self.forgetAtLeast, floatNoted.count * 2)
        }
    }

    /// Adds a window to the tree of the Space it's on; returns the key, or nil if it floats.
    @discardableResult
    private func adopt(_ w: AXWindow, _ info: WindowInfo, _ bundle: String?, target: CGWindowID?,
                       spaces: Private.DisplaySpaces) -> SpaceKey? {
        guard windows[w.id] == nil, !inFlight.contains(w.id) else { return nil }
        if let why = floatReason(w.id, info, app: w.app, bundle: bundle) { noteFloat(w.id, why); return nil }
        guard let key = placeKey(info, spaces: spaces) else { noteFloat(w.id, "its screen shows a full-screen app"); return nil }
        guard !isFree(key.display) else { noteFloat(w.id, "its screen is Free"); return nil }
        let spaces = Private.spaces(ofWindow: w.id)
        // A brand-new window isn't on any Space yet for a moment; it opens on the one showing.
        guard spaces.isEmpty || spaces == [key.space] else {   // another Space, or all Spaces: leave it
            noteFloat(w.id, "on Spaces \(spaces), showing \(key.space)")
            return nil
        }
        return place(w, info, in: key, target: target) ? key : nil
    }

    /// Inserts a window into a Space's tree and records it. False when it can't (no screen, or no tile left to
    /// split): it floats then, and isn't recorded.
    private func place(_ w: AXWindow, _ info: WindowInfo, in key: SpaceKey, target: CGWindowID?) -> Bool {
        guard let screen = screen(key.display) else { return false }
        var tree = trees[key] ?? LayoutTree()
        guard tree.insert(w.id, splitting: target, side: nil, area: screen.usable, gap: gap) else {
            noteFloat(w.id, "no room on its screen")
            return false
        }
        trees[key] = tree
        zoomed[key] = nil   // a new window in the layout: everyone back to their tiles
        windows[w.id] = w
        keyOf[w.id] = key
        if originalFrame[w.id] == nil { originalFrame[w.id] = info.frame }
        floatNoted[w.id] = nil
        Log.info("tile \(w.id) on \(key)")
        return true
    }

    func remove(_ id: CGWindowID, retileAfter: Bool = true) {
        guard let key = keyOf.removeValue(forKey: id) else { return }
        windows[id] = nil
        fixedSize.remove(id)
        if focused == id { focused = nil }
        if zoomed[key] == id { zoomed[key] = nil }
        trees[key]?.remove(id)
        if trees[key]?.isEmpty == true { trees[key] = nil }
        Log.info("untile \(id) on \(key)")
        if retileAfter { retile(key) }
    }

    /// Takes every window of an app out of the layout (quit or hidden), retiling each Space once.
    private func removeAll(ofApp pid: pid_t) {
        var keys: Set<SpaceKey> = []
        for (id, w) in windows where w.app == pid {
            if let key = keyOf[id] { keys.insert(key) }
            remove(id, retileAfter: false)
        }
        for key in keys { retile(key) }
    }

    // MARK: - Spaces and screens

    /// After a Space switch or a screen change: drop trees of screens that are gone, then reconcile the
    /// showing Spaces with the windows actually on them. A Space where nothing changed is not touched,
    /// unless the screens changed (their usable areas may have).
    private func spaceChanged(screensChanged: Bool) {
        guard running else { return }
        let uuids = Set(Screens.current().map(\.uuid))
        // No screens at all is a moment in a reconfiguration (or sleep), not every screen gone: keep the layouts.
        // The screen change that brings them back calls this again.
        guard !uuids.isEmpty else { Log.info("spaces: no screens for now, layouts kept"); return }
        let spaces = Private.allSpaces()
        for key in trees.keys where !uuids.contains(key.display) || spaces[key.display]?.contains(key.space) == false {
            // A gone screen, or a Space that left its screen (moved by a replug, or removed): its windows
            // are adopted again wherever they are now.
            Log.info("screen or Space gone: dropping \(key)")
            dropTree(key)
        }
        tracker.snapshot { [weak self] all in self?.reconcile(with: all, retileAll: screensChanged) }
    }

    /// Forgets a Space's layout and stops its queued retile. Its windows stay where they are, no longer managed.
    private func dropTree(_ key: SpaceKey) {
        cancelRetiles([key])
        needsApply.remove(key)
        zoomed[key] = nil
        for id in trees[key]?.windows ?? [] {
            windows[id] = nil
            keyOf[id] = nil
            fixedSize.remove(id)
            if focused == id { focused = nil }
        }
        trees[key] = nil
    }

    private func reconcile(with all: [(AXWindow, WindowInfo, String?)], retileAll: Bool) {
        guard running else { return }
        let spaces = Private.displaySpaces()
        let showing = showingKeys(active: spaces.active)
        var changed: Set<SpaceKey> = []
        // One window server read for all of them; the Spaces are read only for the ones that still exist (a read of
        // several windows' Spaces gives their union, so that one can't be shared).
        let existing = Private.existingWindows(showing.flatMap { trees[$0]?.windows ?? [] })
        if existing == nil { Log.error("spaces: couldn't read which windows exist, none dropped as closed") }
        for key in showing {
            for id in trees[key]?.windows ?? [] where !inFlight.contains(id) {
                // Gone (closed without our hearing), or moved to another Space. An empty Space list alone
                // isn't enough: a window being created or leaving full screen has none for a moment.
                if existing?.contains(id) ?? true {
                    let spaces = Private.spaces(ofWindow: id)
                    if spaces.isEmpty {
                        Log.info("spaces: \(id) kept, on no Space, \(all.contains { $0.0.id == id } ? "listed" : "unlisted")")
                    }
                    guard !spaces.isEmpty && !spaces.contains(key.space) else { continue }
                }
                remove(id, retileAfter: false)
                changed.insert(key)
            }
        }
        for (w, info, bundle) in Self.onScreenOrder(all) {
            // Filed under another Space than the showing one it's on now (moved in Mission Control while
            // its old Space was hidden): take it out there, adopt it here.
            if let old = keyOf[w.id], !inFlight.contains(w.id), let now = placeKey(info, spaces: spaces), now != old,
               showing.contains(now), Private.spaces(ofWindow: w.id) == [now.space] {
                remove(w.id, retileAfter: false)
                changed.insert(old)
            }
            if windows[w.id] == nil, let key = adopt(w, info, bundle, target: nil, spaces: spaces) { changed.insert(key) }
        }
        if retileAll { changed.formUnion(showing.filter { trees[$0] != nil }) }
        changed.formUnion(needsApply.intersection(showing))
        Log.info("spaces: showing \(showing.map(\.description).sorted()), changed \(changed.map(\.description).sorted())")
        for key in changed { retile(key) }
        updateBorder()
    }

    // MARK: - Keyboard actions

    /// Runs a keyboard action. `pauseAll` is handled by the app delegate before it gets here.
    func perform(_ action: Action) {
        if action == .toggleBorder { toggleBorder(); return }   // works while paused too, like the menu item
        guard running else {
            Log.info("\(action.rawValue): not managing")
            if action == .toggleScreenMode, let s = Self.pointerScreen() { OverlayWindow.flash("Paused", on: s.frame) }
            return
        }
        switch action {
        case .pauseAll:
            break
        case .toggleScreenMode:
            toggleScreenModeHere()
        case .toggleBorder:
            break
        case .moveLeft:
            moveFocused(action) { from, screens in Self.screen(toward: .left, of: from, in: screens) }
        case .moveRight:
            moveFocused(action) { from, screens in Self.screen(toward: .right, of: from, in: screens) }
        case .moveToScreen1:
            moveFocused(action) { from, screens in Self.screen(number: 1, from: from, in: screens) }
        case .moveToScreen2:
            moveFocused(action) { from, screens in Self.screen(number: 2, from: from, in: screens) }
        case .moveToScreen3:
            moveFocused(action) { from, screens in Self.screen(number: 3, from: from, in: screens) }
        case .swapUp:
            swapFocused(toward: .top)
        case .swapDown:
            swapFocused(toward: .bottom)
        case .toggleFloat:
            toggleFloatFocused()
        case .evenSplits:
            evenSplits()
        case .toggleZoom:
            toggleZoomFocused()
        case .flipSplit:
            flipSplitFocused()
        case .showShortcuts:
            break
        }
    }

    /// The nearest screen that way. One showing a full-screen app can't take a tiled window: skip past it.
    private static func screen(toward side: Side, of from: ScreenInfo, in screens: [ScreenInfo]) -> ScreenInfo? {
        let full = Private.fullScreenDisplays()
        let ids = ScreenOrder.inDirection(from: from.uuid, toward: side, in: screens.map { (id: $0.uuid, frame: $0.frame) })
        guard let id = ids.first(where: { !full.contains($0) }) else { return nil }
        return screens.first { $0.uuid == id }
    }

    /// Screen `n`, numbered left to right; nil if it's this one, missing, or showing a full-screen app.
    private static func screen(number n: Int, from: ScreenInfo, in screens: [ScreenInfo]) -> ScreenInfo? {
        let order = ScreenOrder.leftToRight(screens.map { (id: $0.uuid, frame: $0.frame) })
        guard n >= 1, n <= order.count else { return nil }
        let id = order[n - 1]
        guard id != from.uuid, !Private.fullScreenDisplays().contains(id) else { return nil }
        return screens.first { $0.uuid == id }
    }

    /// The frontmost app's focused window, read on that app's queue; the body runs on main.
    private func withFocused(_ body: @escaping @MainActor @Sendable (AXWindow?, WindowInfo?) -> Void) {
        guard let app = NSWorkspace.shared.frontmostApplication, let watcher = tracker.appWatcher(app.processIdentifier) else {
            body(nil, nil)
            return
        }
        watcher.queue.async {
            let w = watcher.focusedWindow()
            let info = w.flatMap { WindowInfo($0) }
            DispatchQueue.main.async { MainActor.assumeIsolated { body(w, info) } }
        }
    }

    private func moveFocused(_ action: Action,
                             to choose: @escaping @MainActor @Sendable (ScreenInfo, [ScreenInfo]) -> ScreenInfo?) {
        withFocused { w, info in
            guard self.running, let w, let info else { Log.info("\(action.rawValue): no focused window"); return }
            let screens = Screens.current()
            guard let from = Screens.containing(info.frame, in: screens) else { return }
            guard let to = choose(from, screens) else {
                Log.info("\(action.rawValue) \(w.id): no screen there that can take it")
                return
            }
            guard info.fullScreen else { self.finishMove(w, info, to: to.uuid, action: action); return }
            // Leave macOS full screen first, and wait until the window is back on a desktop Space.
            guard let watcher = self.tracker.appWatcher(w.app) else { return }
            self.inFlight.insert(w.id)
            Log.info("\(action.rawValue) \(w.id): leaving full screen")
            let queue = watcher.queue
            queue.async {
                w.setFullScreen(false)
                Self.afterLeavingFullScreen(w, polls: 0, queue: queue) { after in
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated { self.finishMove(w, after, to: to.uuid, action: action) }
                    }
                }
            }
        }
    }

    /// On the app's queue: waits (up to 3 s, looking every 0.1 s) until the window is out of full screen, then for
    /// the exit animation (0.8 s), and reads it. The waits are scheduled, not slept, so the app's other window
    /// events aren't held up meanwhile.
    nonisolated private static func afterLeavingFullScreen(_ w: AXWindow, polls: Int, queue: DispatchQueue,
                                                           then done: @escaping @Sendable (WindowInfo?) -> Void) {
        if w.isFullScreen && polls < 30 {
            queue.asyncAfter(deadline: .now() + 0.1) { afterLeavingFullScreen(w, polls: polls + 1, queue: queue, then: done) }
            return
        }
        queue.asyncAfter(deadline: .now() + 0.8) { done(WindowInfo(w)) }
    }

    private func finishMove(_ w: AXWindow, _ info: WindowInfo?, to uuid: String, action: Action) {
        guard running, let info, let screen = screen(uuid), let watcher = tracker.appWatcher(w.app) else {
            inFlight.remove(w.id)
            return
        }
        let wasTiled = windows[w.id] != nil
        remove(w.id)   // its old tree closes the gap
        inFlight.insert(w.id)
        if let key = currentKey(for: uuid), !Private.fullScreenDisplays().contains(uuid), !isFree(uuid),
           wasTiled || floatReason(w.id, info, app: w.app, bundle: watcher.bundleID) == nil,
           place(w, info, in: key, target: nil) {   // splits the largest tile, or fills an empty screen
            retile(key)
            Log.info("\(action.rawValue) \(w.id) → \(key)")
        } else {
            // A floating window keeps its size, centred on the new screen; a tiled one going to a Free screen gets
            // back its size from before it was first tiled.
            let own = wasTiled ? (originalFrame[w.id]?.size ?? info.frame.size) : info.frame.size
            let frame = Geometry.centred(own, in: screen.usable, margin: 0)
            watcher.queue.async { w.setFrame(frame) }
            Log.info("\(action.rawValue) \(w.id) → \(uuid.prefix(8)) (floating)")
        }
        // Same serial queue, so this runs after the frames land: focus it, then let reconcile see it again.
        watcher.queue.async {
            w.focus()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                MainActor.assumeIsolated { _ = self.inFlight.remove(w.id) }
            }
        }
    }

    private func swapFocused(toward side: Side) {
        withFocused { w, _ in
            guard self.running, let w, let key = self.keyOf[w.id], var tree = self.trees[key],
                  let screen = self.screen(key.display),
                  let other = tree.neighbor(of: w.id, toward: side, area: screen.usable) else {
                Log.info("swap: nothing \(side == .top ? "above" : "below")")
                return
            }
            tree.swap(w.id, other)
            self.trees[key] = tree
            self.zoomed[key] = nil
            Log.info("swap \(w.id) ↔ \(other) on \(key)")
            self.retile(key)
        }
    }

    private func toggleFloatFocused() {
        withFocused { w, info in
            guard self.running, let w, let info else { Log.info("float: no focused window"); return }
            if let key = self.keyOf[w.id] {
                // Tiled → floating: back to its own size from before it was tiled, centred on its screen.
                self.userFloated.insert(w.id)
                self.remove(w.id)
                guard let screen = self.screen(key.display), let watcher = self.tracker.appWatcher(w.app) else { return }
                let own = self.originalFrame[w.id]?.size ?? info.frame.size
                let frame = Geometry.centred(own, in: screen.usable, margin: self.gap)
                watcher.queue.async { w.setFrame(frame) }
                self.noteFloat(w.id, "floated by hand")
            } else {
                // Floating → tiled, even when small or on the float list: the user asked.
                let bundle = self.tracker.appWatcher(w.app)?.bundleID
                if let why = self.floatReason(w.id, info, app: w.app, bundle: bundle, byHand: true) {
                    Log.info("tile \(w.id) by hand: can't, \(why)")
                    return
                }
                guard let key = self.placeKey(info) else { return }
                guard !self.isFree(key.display) else { Log.info("tile \(w.id) by hand: its screen is Free"); return }
                guard self.place(w, info, in: key, target: nil) else { Log.info("tile \(w.id) by hand: can't, no room"); return }
                self.userFloated.remove(w.id)
                self.focused = w.id
                self.retile(key)
            }
        }
    }

    /// ⌃⌥Return: the focused tiled window fills its screen, or goes back to its tile. ⌃⌥F (float) is separate.
    private func toggleZoomFocused() {
        withFocused { w, _ in
            guard self.running, let w, let key = self.keyOf[w.id] else { Log.info("zoom: no tiled window focused"); return }
            if self.zoomed[key] == w.id {
                self.zoomed[key] = nil
                Log.info("unzoom \(w.id) on \(key)")
            } else {
                self.zoomed[key] = w.id
                Log.info("zoom \(w.id) on \(key)")
            }
            self.retile(key, treeChanged: false)
            // Same queue as its new frame: raised over the others once it has it.
            if self.zoomed[key] == w.id, let watcher = self.tracker.appWatcher(w.app) { watcher.queue.async { w.focus() } }
        }
    }

    /// ⌃⌥R: the focused window's split turns the other way (side by side ↔ one above the other).
    private func flipSplitFocused() {
        withFocused { w, _ in
            guard self.running, let w, let key = self.keyOf[w.id], var tree = self.trees[key],
                  let screen = self.screen(key.display),
                  tree.flipSplit(of: w.id, area: screen.usable, gap: self.gap) else { Log.info("flip: no split to flip, or no room"); return }
            self.trees[key] = tree
            self.zoomed[key] = nil
            Log.info("flip split of \(w.id) on \(key)")
            self.retile(key)
        }
    }

    /// "This screen": the focused window's, else the one under the pointer.
    private func evenSplits() {
        withFocused { w, info in
            guard self.running else { return }
            var key: SpaceKey?
            if let w, let k = self.keyOf[w.id] {
                key = k
            } else if let info, let s = Screens.containing(info.frame, in: Screens.current()) {
                key = self.currentKey(for: s.uuid)
            } else if let s = Self.pointerScreen() {
                key = self.currentKey(for: s.uuid)
            }
            guard let key, var tree = self.trees[key], let screen = self.screen(key.display) else {
                Log.info("even splits: nothing tiled here")
                return
            }
            guard tree.resetRatios(area: screen.usable, gap: self.gap) else { Log.info("even splits on \(key): no room"); return }
            self.trees[key] = tree
            Log.info("even splits on \(key)")
            self.retile(key)
        }
    }

    // MARK: - Tile / Free per screen

    func isFree(_ display: String) -> Bool { screenModes[display] == .free }

    /// ⌃⌥T on "this screen": the focused window's, else the one under the pointer.
    private func toggleScreenModeHere() {
        withFocused { _, info in
            guard self.running else { return }
            let screens = Screens.current()
            guard let s = info.flatMap({ Screens.containing($0.frame, in: screens) }) ?? Self.pointerScreen() else { return }
            self.setScreenMode(self.isFree(s.uuid) ? .tile : .free, for: s.uuid)
            OverlayWindow.flash(self.isFree(s.uuid) ? "Free" : "Tile", on: s.frame)
        }
    }

    /// Switches a screen and saves it. Tile → Free: its windows stay where they are. Free → Tile: they tile, in
    /// on-screen order.
    func setScreenMode(_ mode: ScreenMode, for display: String) {
        guard (screenModes[display] ?? .tile) != mode else { return }
        screenModes[display] = mode == .free ? .free : nil
        onScreenModesChanged?(screenModes)
        Log.info("screen \(display.prefix(8)): \(mode.rawValue)")
        applyScreenModes()
    }

    /// From the config (launch or reload).
    func loadScreenModes(_ modes: [String: ScreenMode]) {
        screenModes = modes.filter { $0.value == .free }
        applyScreenModes()
    }

    private func applyScreenModes() {
        guard running else { return }
        for key in trees.keys where isFree(key.display) { dropTree(key) }
        updateBorder()
        spaceChanged(screensChanged: false)   // a screen back to Tile adopts its windows
    }

    private static func pointerScreen() -> ScreenInfo? {
        let p = pointerAX()
        return Screens.current().first { $0.frame.contains(p) }
    }

    // MARK: - Applying frames

    /// After the config changed (the gap): every Space again; hidden ones when they show.
    func retileAll() { for key in trees.keys { retile(key) } }

    /// Stops what these Spaces' retiles still have queued. A frame change already sent to an app can't be recalled.
    func cancelRetiles(_ keys: Set<SpaceKey>) {
        for key in keys { retiles.removeValue(forKey: key)?.cancel.cancel() }
    }

    /// Spaces whose latest retile still has work queued or size retries to go.
    var unfinishedRetiles: Set<SpaceKey> { Set(retiles.filter { $0.value.appsLeft > 0 }.keys) }

    /// One app is done with its part of a retile.
    private func retileFinished(_ key: SpaceKey, generation: UInt64) {
        if retiles[key]?.generation == generation { retiles[key]?.appsLeft -= 1 }
    }

    /// Applies the tree's frames to its windows, each app on its own queue. Only for a Space that's showing.
    func retile(_ key: SpaceKey, treeChanged: Bool = true) {
        assertInvariants()
        // Whatever an earlier retile of this Space still has queued is out of date now.
        cancelRetiles([key])
        guard running, let tree = trees[key], let screen = screen(key.display) else { needsApply.remove(key); return }
        // Nothing moves while the user drags or resizes (spec › Mouse): applied when the drag ends.
        if drag != nil { heldRetiles.insert(key); return }
        guard Private.activeSpace(forDisplay: key.display) == key.space else { needsApply.insert(key); return }
        needsApply.remove(key)
        let usable = screen.usable
        if treeChanged { for id in tree.windows { fixedSize.remove(id); roomMade.remove(id) } }   // try every size again
        let frames = tree.frames(in: screen.usable, gap: gap, zoomed: zoomed[key])
        if frames.isEmpty { Log.info("retile \(key): no room for \(tree.windows.count) tiles, windows stay where they are") }
        var byApp: [pid_t: [(AXWindow, CGRect)]] = [:]
        for (id, f) in frames where !fixedSize.contains(id) {
            if let w = windows[id] { byApp[w.app, default: []].append((w, f)) }
        }
        retileGeneration &+= 1
        let generation = retileGeneration
        let cancel = CancelFlag()
        retiles[key] = (generation, cancel, appsLeft: 0)
        for (pid, items) in byApp {
            guard let queue = tracker.appWatcher(pid)?.queue else { continue }
            retiles[key]?.appsLeft += 1
            queue.async {
                guard !cancel.isCancelled else { return }
                var set: [CGWindowID] = []
                var pending: [SizeRetry] = []
                for (w, target) in items {
                    if cancel.isCancelled { break }
                    if let now = w.frame(), Self.close(now, target) { continue }
                    set.append(w.id)
                    w.setFrame(target)
                    guard let after = w.frame(), !Self.close(after.size, target.size) else { continue }
                    pending.append(SizeRetry(window: w, target: target, after: after))
                }
                // Marked from here, after the frame change: its move events reach main after this mark.
                self.markSelfMovedFromQueue(set)
                // Some apps take the new size a moment later (an animation), and a window that just changed
                // screens may still be held to the old screen's height: ask again, waiting a little longer each
                // time, before deciding it keeps its own size. The waits are scheduled on the app's queue, not
                // slept, so its window events aren't held up meanwhile.
                self.retrySizes(pending, waits: Self.sizeRetryWaits[...], usable: usable, key: key,
                                generation: generation, cancel: cancel, queue: queue)
            }
        }
    }

    /// On an app's queue: sets each pending window's frame again, waits, reads it back, and repeats for the ones
    /// still not at their tile's size. When the waits run out, those keep their own size and are reported to main.
    nonisolated private func retrySizes(_ pending: [SizeRetry], waits: ArraySlice<Double>, usable: CGRect, key: SpaceKey,
                                        generation: UInt64, cancel: CancelFlag, queue: DispatchQueue) {
        guard !cancel.isCancelled else { return }
        guard !pending.isEmpty else {
            DispatchQueue.main.async { MainActor.assumeIsolated { self.retileFinished(key, generation: generation) } }
            return
        }
        guard let wait = waits.first else {
            var refused: [(CGWindowID, CGSize)] = []
            var set: [CGWindowID] = []
            for r in pending where !cancel.isCancelled {
                // It keeps its own size; shifted, if need be, so it doesn't hang off its screen.
                refused.append((r.window.id, r.after.size))
                let inside = Geometry.shiftedInside(CGRect(origin: r.target.origin, size: r.after.size), usable)
                if !Self.close(inside, r.after) { r.window.setFrame(inside); set.append(r.window.id) }
            }
            markSelfMovedFromQueue(set)
            let ids = refused
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.refusedTiles(ids, on: key, generation: generation)
                    self.retileFinished(key, generation: generation)
                }
            }
            return
        }
        for r in pending where !cancel.isCancelled { r.window.setFrame(r.target) }
        markSelfMovedFromQueue(pending.map(\.window.id))
        queue.asyncAfter(deadline: .now() + wait) {
            guard !cancel.isCancelled else { return }
            var still: [SizeRetry] = []
            for var r in pending {
                if let again = r.window.frame() { r.after = again }
                if !Self.close(r.after.size, r.target.size) { still.append(r) }
            }
            self.retrySizes(still, waits: waits.dropFirst(), usable: usable, key: key,
                            generation: generation, cancel: cancel, queue: queue)
        }
    }

    /// Debug builds: every managed window is in exactly the tree `keyOf` files it under, and every tree's windows are
    /// managed. Checked at each retile, which follows every change to the trees.
    func assertInvariants() {
        #if DEBUG
        var inTrees: [CGWindowID: SpaceKey] = [:]
        var problems: [String] = []
        for (key, tree) in trees {
            for id in tree.windows {
                if let other = inTrees[id] { problems.append("\(id) in \(other) and \(key)") }
                inTrees[id] = key
            }
        }
        if Set(windows.keys) != Set(inTrees.keys) {
            problems.append("managed \(windows.keys.sorted()) but in trees \(inTrees.keys.sorted())")
        }
        for (id, key) in inTrees where keyOf[id] != key {
            problems.append("\(id) in \(key) but filed under \(keyOf[id].map(\.description) ?? "nil")")
        }
        if Set(keyOf.keys) != Set(windows.keys) { problems.append("keyOf \(keyOf.keys.sorted()) ≠ managed") }
        guard !problems.isEmpty else { return }
        Log.error("invariants broken: \(problems.joined(separator: "; "))")
        assertionFailure("Manager invariants broken: \(problems.joined(separator: "; "))")
        #endif
    }

    nonisolated private func markSelfMovedFromQueue(_ ids: [CGWindowID]) {
        guard !ids.isEmpty else { return }
        DispatchQueue.main.async { MainActor.assumeIsolated { self.markSelfMoved(ids) } }
    }

    /// Windows that kept a size other than their tile's (an app's minimum size). The first time, their tiles grow to
    /// that size and the neighbours make room; after that (or when there's no room to give), they're fixed size.
    /// Only for the Space's latest retile: an older one's sizes were measured against a tree that has since changed.
    private func refusedTiles(_ refused: [(CGWindowID, CGSize)], on key: SpaceKey, generation: UInt64) {
        guard running, drag == nil, retiles[key]?.generation == generation, let screen = screen(key.display) else { return }
        var grown = false
        for (id, size) in refused where keyOf[id] == key {
            if !roomMade.contains(id), zoomed[key] != id,
               trees[key]?.makeRoom(for: id, size: size, area: screen.usable, gap: gap) == true {
                roomMade.insert(id)
                grown = true
                Log.info("make room \(id) on \(key): \(Int(size.width))x\(Int(size.height))")
            } else {
                fixedSize.insert(id)
                Log.info("fixed size \(id)")
            }
        }
        if grown { retile(key, treeChanged: false) }
    }

    /// Windows we just moved: their move events in the next 0.5 s aren't the user's drags.
    private func markSelfMoved(_ ids: [CGWindowID]) {
        let now = Date()
        selfMoved = selfMoved.filter { $0.value > now }
        for id in ids { selfMoved[id] = now.addingTimeInterval(0.5) }
    }

    nonisolated private static func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 1 && abs(a.minY - b.minY) <= 1 && close(a.size, b.size)
    }

    nonisolated private static func close(_ a: CGSize, _ b: CGSize) -> Bool {
        abs(a.width - b.width) <= 1 && abs(a.height - b.height) <= 1
    }

    // MARK: - Focus border

    private func toggleBorder() {
        borderStyle.enabled.toggle()
        onBorderToggled?(borderStyle.enabled)
        if let s = Self.pointerScreen() { OverlayWindow.flash(borderStyle.enabled ? "Border on" : "Border off", on: s.frame) }
    }

    /// Shows the border around the focused window, or hides it: off, paused, dragging, no window focused, or that
    /// window's Space not showing. Tiled: solid. Floating because Kosmonavt or you chose so (⌃⌥F, ⌥-drop, the float
    /// list, small, fixed size): `[border] float` (dashed by default). Dialogs, sheets and windows on Free screens get
    /// none. Called after every window event, so it follows moves and resizes.
    func updateBorder() {
        guard running, borderStyle.enabled, drag == nil, settling == nil, let id = front else { border.hide(); return }
        let showing: Set<SpaceKey>
        if let c = showingCache, c.until > Date() {
            showing = c.keys
        } else {
            showing = showingKeys()
            showingCache = (showing, Date().addingTimeInterval(Self.showingTTL))
        }
        if windows[id] != nil {
            guard let key = keyOf[id], showing.contains(key), let frame = Private.bounds(of: id) else { border.hide(); return }
            border.show(around: frame, window: id)
        } else if let frame = Private.bounds(of: id),
                  !Set(Private.spaces(ofWindow: id)).isDisjoint(with: showing.map(\.space)),
                  case let look = borderStyle.forFloating(
                      reason: floatNoted[id],
                      onFreeScreen: Screens.containing(frame, in: Screens.current()).map { isFree($0.uuid) } ?? false),
                  look != .none {
            border.show(around: frame, window: id, dashed: look == .dashed)
        } else {
            border.hide()
        }
    }

    /// The focused floating window moved or resized: hide its border until it settles.
    private func floatMoved(_ id: CGWindowID) {
        guard id == front, windows[id] == nil, border.window == id || settling != nil else { return }
        settling?.cancel()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.settling = nil; self?.updateBorder() }
        }
        settling = item
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settleDelay, execute: item)
    }
}
