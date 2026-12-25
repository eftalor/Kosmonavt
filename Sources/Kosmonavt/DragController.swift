import AppKit
import KosmonavtCore

/// A drag or resize of a managed window by the user, from the first `.moved`/`.resized` with the button down to
/// the release. Polled at 30 Hz while it lasts (button, pointer, ⌥, Esc): nothing runs between drags.
struct DragState {
    let id: CGWindowID
    let source: SpaceKey
    /// Its frame when the drag began: tells a resize from a move to a screen where macOS changes its size.
    let start: CGRect
    var resizing: Bool
    var cancelled = false
    var target: (key: SpaceKey, area: CGRect, drop: DropTarget)?
    let screens: [ScreenInfo]
    /// Each screen's showing Space, and the screens showing a full-screen app: read when the drag begins and again
    /// on a Space switch (`spacesSwitched`), not on every tick.
    var active: [String: UInt64]
    var fullScreen: Set<String>
    /// It was zoomed when the drag began (the zoom ends there): a resize of it is dropped, not learned by the tree.
    var wasZoomed = false
}

extension Manager {
    /// From the tracker: a managed window moved or resized. Our own frame changes are ignored for 0.5 s. The button
    /// counts as it was when the event arrived (`heldAt`): after a quick throw it's up again by now, and the first
    /// `dragTick` then ends the drag at once. When it was up already, `press` tells whether this was a throw.
    func windowChanged(_ id: CGWindowID, resized: Bool, heldAt: Date?) {
        guard running, let source = keyOf[id] else { return }
        if var d = drag {
            if d.id == id, resized, !d.resizing, let now = Private.bounds(of: id), Geometry.isResize(from: d.start, to: now) {
                d.resizing = true; d.target = nil; drag = d; overlay.hide()
            }
            return
        }
        let thrownAt = heldAt == nil ? press?.thrown(id, now: Date()) : nil
        guard let heldAt = heldAt ?? thrownAt else { return }
        if heldAt <= dragEnded { return }   // the last of a drag that's already finished
        if let until = selfMoved[id], until > Date() { return }
        // Only the window the user holds: the pointer is on it (an app moving itself while the button is down
        // elsewhere isn't a drag). A little slack for the resize handles outside the frame. A throw's press was on it.
        let p = Self.pointerAX()
        guard let bounds = Private.bounds(of: id), thrownAt != nil || bounds.insetBy(dx: -8, dy: -8).contains(p) else { return }
        let spaces = Private.displaySpaces()
        drag = DragState(id: id, source: source, start: bounds, resizing: resized, screens: Screens.current(),
                         active: spaces.active, fullScreen: spaces.fullScreen, wasZoomed: zoomed[source] == id)
        zoomed[source] = nil
        // Retiles still under way stop now, and run again when the drag ends.
        let unfinished = unfinishedRetiles
        cancelRetiles(unfinished)
        heldRetiles.formUnion(unfinished)
        Log.info("\(resized ? "resize" : "drag") \(id) begins")
        dragTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.dragTick() }
        }
    }

    /// Follows presses of the left button (`press`) while Kosmonavt manages windows. A monitor only listens: it can't
    /// hold up or block a click.
    func watchMouse(_ on: Bool) {
        if let mouseMonitor { NSEvent.removeMonitor(mouseMonitor) }
        press = nil
        mouseMonitor = !on ? nil : NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { [weak self] e in
            let down = e.type == .leftMouseDown, window = CGWindowID(clamping: e.windowNumber)
            guard let p = e.cgEvent?.location else { return }
            MainActor.assumeIsolated {
                if down { self?.press = MousePress(on: window, from: p) } else { self?.press?.released(at: Date(), to: p) }
            }
        }
    }

    /// A Space switch during a drag (a window held at a screen's edge can switch it): read the showing Spaces again.
    func spacesSwitched() {
        guard var d = drag else { return }
        let spaces = Private.displaySpaces()
        d.active = spaces.active
        d.fullScreen = spaces.fullScreen
        drag = d
    }

    /// Stops a drag without dropping (pause, or Kosmonavt stopping).
    func endDrag() {
        dragTimer?.invalidate()
        dragTimer = nil
        if drag != nil { dragEnded = Date() }
        drag = nil
        overlay.hide()
    }

    /// The retiles that waited for the drag: after the drop, so the dropped window doesn't visit its old tile first.
    private func applyHeldRetiles() {
        let held = heldRetiles
        heldRetiles = []
        for key in held { retile(key) }
    }

    private func dragTick() {
        guard var d = drag else { endDrag(); return }
        if !d.cancelled, CGEventSource.keyState(.combinedSessionState, key: 53) {   // Esc
            d.cancelled = true
            d.target = nil
            drag = d
            overlay.hide()
            Log.info("drag \(d.id) cancelled")
        }
        if NSEvent.pressedMouseButtons & 1 == 0 { endDrag(); finish(d); applyHeldRetiles(); updateBorder(); return }
        guard !d.resizing, !d.cancelled else { return }
        let p = Self.pointerAX()
        guard !NSEvent.modifierFlags.contains(.option),
              let screen = d.screens.first(where: { $0.frame.contains(p) }),
              !d.fullScreen.contains(screen.uuid), let space = d.active[screen.uuid] else {
            d.target = nil; drag = d; overlay.hide(); return
        }
        let key = SpaceKey(display: screen.uuid, space: space)
        let tree = trees[key] ?? LayoutTree()
        let t = dropTarget(at: p, area: screen.usable, tiles: tree.frames(in: screen.usable, gap: gap),
                           dragged: d.id, isFree: isFree(screen.uuid))
        d.target = (key, screen.usable, t)
        drag = d
        if let f = previewFrame(for: t, tree: tree, dragged: d.id, area: screen.usable, gap: gap) {
            overlay.show(frame: f)
        } else {
            overlay.hide()
        }
    }

    private func finish(_ d: DragState) {
        guard running, windows[d.id] != nil, keyOf[d.id] == d.source else { return }
        if d.cancelled { backToTile(d); return }
        if d.resizing, d.wasZoomed { backToTile(d); return }
        if d.resizing { finishResize(d.id); return }
        if NSEvent.modifierFlags.contains(.option) {                       // ⌥ at release: float where dropped
            userFloated.insert(d.id)
            Log.info("drop \(d.id): float (⌥)")
            remove(d.id)
            noteFloat(d.id, "floated by hand")
            return
        }
        if let target = d.target, target.drop == .free { dropOnFree(d.id); return }
        guard let target = d.target, target.drop != .stay else {
            backToTile(d)                                                   // own spot, or nowhere to tile: back
            return
        }
        if !drop(d.id, from: d.source, to: target.key, area: target.area, target.drop) { backToTile(d) }
    }

    /// The dragged window goes back to its tile. One marked fixed size is skipped by `retile`, so it would stay
    /// where it was dropped: it gets another try (and, refusing again, is put at its tile's corner).
    private func backToTile(_ d: DragState) {
        Log.info("drop \(d.id): back to its tile")
        fixedSize.remove(d.id)
        roomMade.remove(d.id)
        retile(d.source, treeChanged: false)
    }

    /// False when the target tree has no tile left to split, or the target window closed just before the release:
    /// nothing changes, and the caller sends it back.
    private func drop(_ id: CGWindowID, from source: SpaceKey, to key: SpaceKey, area: CGRect, _ t: DropTarget) -> Bool {
        var moving: [CGWindowID] = [id]   // the windows changing display
        if key != source, case .swap(let other) = t {
            // Across screens the two windows trade places: each takes the other's spot in the other's tree.
            guard var from = trees[source], var to = trees[key], to.windows.contains(other) else {
                Log.info("drop \(id) on \(key): \(t), target gone")
                return false
            }
            Log.info("drop \(id) on \(key): \(t)")
            from.swap(id, other)
            to.swap(other, id)
            trees[source] = from
            trees[key] = to
            keyOf[other] = source
            moving.append(other)
        } else {
            var to = trees[key] ?? LayoutTree()
            guard apply(t, to: &to, dragged: id, area: area, gap: gap) else {
                Log.info("drop \(id) on \(key): \(t), no room or target gone")
                return false
            }
            Log.info("drop \(id) on \(key): \(t)")
            if key != source {
                trees[source]?.remove(id)
                if trees[source]?.isEmpty == true { trees[source] = nil }
            }
            trees[key] = to
        }
        zoomed[source] = nil
        zoomed[key] = nil
        keyOf[id] = key
        if key != source {
            // They change display (both of them, for a swap): reconcile leaves them alone until they have landed.
            inFlight.formUnion(moving)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self, moving] in
                MainActor.assumeIsolated { self?.inFlight.subtract(moving) }
            }
            retile(source)
        }
        retile(key)
        return true
    }

    /// Dropped on a Free screen: it leaves the layout and gets back its size from before it was first tiled, its
    /// top-left where it was dropped.
    private func dropOnFree(_ id: CGWindowID) {
        guard let w = windows[id], let queue = tracker.appWatcher(w.app)?.queue else { return }
        let own = originalFrame[id]?.size
        remove(id)
        Log.info("drop \(id) on a Free screen")
        let p = Self.pointerAX()
        guard let own, let usable = Screens.current().first(where: { $0.frame.contains(p) })?.usable else { return }
        // Its own size, but no bigger than this screen, and kept on it.
        let size = CGSize(width: min(own.width, usable.width), height: min(own.height, usable.height))
        queue.async {
            guard let now = w.frame() else { return }
            w.setFrame(Geometry.shiftedInside(CGRect(origin: now.origin, size: size), usable))
        }
    }

    /// After the user resized a tiled window: the tree takes the new size, the others make room.
    private func finishResize(_ id: CGWindowID) {
        guard let w = windows[id], let queue = tracker.appWatcher(w.app)?.queue else { return }
        queue.async {
            let f = w.frame()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let f, let key = self.keyOf[id], let screen = self.screen(key.display) else { return }
                    self.trees[key]?.resize(id, to: f, area: screen.usable, gap: self.gap)
                    Log.info("resize \(id) on \(key)")
                    self.retile(key)
                }
            }
        }
    }
}
