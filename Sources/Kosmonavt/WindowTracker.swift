import AppKit
import ApplicationServices
import Synchronization

/// What the tracker learned about a window, read on the app's queue (AX calls never run on main).
struct WindowInfo: Sendable {
    let frame: CGRect
    let standard: Bool
    let resizable: Bool
    let minimized: Bool
    let fullScreen: Bool
    let filePanel: Bool

    /// Anything but a standard window (popovers, sheets, tooltips: most windows created) floats for that alone, so
    /// what else would float it isn't asked for: three Accessibility calls fewer each. `fullScreen` is still read
    /// (moving the focused window checks it).
    init?(_ w: AXWindow) {
        guard let f = w.frame() else { return nil }
        frame = f; standard = w.isStandard; fullScreen = w.isFullScreen
        if standard {
            resizable = w.isResizable; minimized = w.isMinimized; filePanel = w.isFilePanel
        } else {
            resizable = false; minimized = false; filePanel = false
        }
    }
}

enum TrackerEvent: Sendable {
    case existing([(AXWindow, WindowInfo, String?)])   // every window at start or rescan, with bundle IDs
    case created(AXWindow, WindowInfo, String?)
    case destroyed(CGWindowID)
    /// `heldAt`: when the event reached Kosmonavt, if the mouse button was down then (nil: it was up). Read before the
    /// app's queue, which can hold the event until after a quick drag's release.
    case moved(CGWindowID, heldAt: Date?)
    case resized(CGWindowID, heldAt: Date?)
    case focused(CGWindowID?, pid_t)   // nil: the app has no focused window
    case minimized(CGWindowID)
    case appTerminated(pid_t)
    case appHidden(pid_t)
    case appUnhidden(pid_t)
}

/// One per running regular app: its AXObserver and the serial queue all its AX calls run on.
final class AppWatcher: @unchecked Sendable {
    let pid: pid_t
    let bundleID: String?
    let queue: DispatchQueue
    private let appElement: AXUIElement
    private var observer: AXObserver?
    private var known: [AXWindow] = []          // touched only on `queue`
    private var watched: Set<CGWindowID> = []   // known, with every notification registered; touched only on `queue`
    private var stopped = false                  // touched only on `queue`
    fileprivate let send: @Sendable (TrackerEvent) -> Void

    init(pid: pid_t, bundleID: String?, send: @escaping @Sendable (TrackerEvent) -> Void) {
        self.pid = pid
        self.bundleID = bundleID
        self.send = send
        queue = DispatchQueue(label: "kosmonavt.app.\(pid)")
        appElement = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appElement, 0.5)
    }

    /// Starts watching; nil when the app isn't ready for Accessibility yet (just launched), so the caller retries.
    /// `lastTry`: an app that still refuses the window-created notification is managed anyway (its windows tile;
    /// new ones are found at the next Space switch or focus change), as before retries existed.
    func tryStart(lastTry: Bool = false) -> [(AXWindow, WindowInfo, String?)]? {
        guard !stopped, observer == nil else { return [] }   // stopped before a delayed start ran
        var obs: AXObserver?
        guard AXObserverCreate(pid, axCallback, &obs) == .success, let obs else { return nil }
        let me = Unmanaged.passUnretained(self).toOpaque()
        if AXObserverAddNotification(obs, appElement, kAXWindowCreatedNotification as CFString, me) != .success {
            guard lastTry else { return nil }
            Log.error("app \(pid): no window-created notifications; its new windows are found later")
        }
        guard register(obs, appElement, kAXFocusedWindowChangedNotification) || lastTry else { return nil }
        observer = obs
        // Switching macOS tabs sends this one but no focused-window change (seen with Finder). An app that refuses it is
        // managed all the same.
        _ = register(obs, appElement, kAXMainWindowChangedNotification)
        // Common modes: events also arrive while a menu is open (Kosmonavt's own), not only once it closes.
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(obs), .commonModes)
        return AXWindow.all(ofApp: pid).compactMap { w in
            watch(w)
            return WindowInfo(w).map { (w, $0, bundleID) }
        }
    }

    /// The app's focused window (on `queue`), watched from now on.
    func focusedWindow() -> AXWindow? {
        guard !stopped, let el = AXWindow.element(appElement, kAXFocusedWindowAttribute) else { return nil }
        guard let w = lookup(el) ?? AXWindow(app: pid, element: el) else { return nil }
        watch(w)
        return w
    }

    /// The app's windows now (on `queue`); starts watching any not seen before.
    func snapshot() -> [(AXWindow, WindowInfo, String?)] {
        guard !stopped else { return [] }
        return AXWindow.all(ofApp: pid).compactMap { w in
            watch(w)
            return WindowInfo(w).map { (w, $0, bundleID) }
        }
    }

    /// The observer's source is removed on main, the thread its callbacks run on, and this watcher stays
    /// alive until then: a callback already under way can't reach a freed watcher through its refcon.
    func stop() {
        queue.async {
            self.stopped = true
            self.known = []
            self.watched = []
            guard let obs = self.observer else { return }
            self.observer = nil
            nonisolated(unsafe) let o = obs
            DispatchQueue.main.async {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(o), .commonModes)
                withExtendedLifetime(self) {}
            }
        }
    }

    /// Watched only once every notification is registered: a busy app can refuse, and the next snapshot (or switch to
    /// the app) then tries again. Stops at the first refusal, since each one can take the full 0.5 s timeout.
    /// Known as soon as the first one is (its destruction), so the events that do arrive find their window.
    private func watch(_ w: AXWindow) {
        guard let obs = observer, !watched.contains(w.id) else { return }
        for n in [kAXUIElementDestroyedNotification, kAXWindowMovedNotification, kAXWindowResizedNotification,
                  kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification] {
            guard register(obs, w.element, n) else { return }
            if !known.contains(where: { $0.id == w.id }) { known.append(w) }
        }
        watched.insert(w.id)
    }

    /// False when it's worth trying again. Registered by an earlier try, or never supported by this element: done.
    private func register(_ obs: AXObserver, _ el: AXUIElement, _ name: String) -> Bool {
        let result = AXObserverAddNotification(obs, el, name as CFString, Unmanaged.passUnretained(self).toOpaque())
        switch result {
        case .success, .notificationAlreadyRegistered, .notificationUnsupported: return true
        case .invalidUIElement: return false   // closed meanwhile (helper windows come and go): not worth a log line
        default:
            Log.error("app \(pid): \(name) not registered (error \(result.rawValue))")
            return false
        }
    }

    /// Reports the app's focused window (on `queue`). A stopped watcher says nothing: its nil would take the border
    /// away from the window its successor reported.
    func reportFocus() {
        guard !stopped else { return }
        send(.focused(focusedWindow()?.id, pid))
    }

    private func lookup(_ el: AXUIElement) -> AXWindow? { known.first { CFEqual($0.element, el) } }

    /// Runs on `queue`. A callback that was already on its way when the watcher stopped is dropped.
    fileprivate func handle(_ name: String, _ el: AXUIElement, heldAt: Date?) {
        guard !stopped else { return }
        switch name {
        case kAXWindowCreatedNotification, kAXWindowDeminiaturizedNotification:
            guard let w = lookup(el) ?? AXWindow(app: pid, element: el), let info = WindowInfo(w) else { return }
            watch(w)
            send(.created(w, info, bundleID))
        case kAXFocusedWindowChangedNotification:
            if let w = lookup(el) ?? AXWindow(app: pid, element: el) {
                Log.info("tabs? focus event \(w.id)")
                send(.focused(w.id, pid))
                return
            }
            // The event can come without a usable window: ask the app.
            let now = focusedWindow()?.id
            Log.info("tabs? focus event without a window; the app says \(now.map(String.init) ?? "none")")
            send(.focused(now, pid))
        case kAXMainWindowChangedNotification: reportFocus()
        case kAXUIElementDestroyedNotification:
            guard let w = lookup(el) else { return }
            known.removeAll { $0.id == w.id }
            watched.remove(w.id)
            send(.destroyed(w.id))
        case kAXWindowMovedNotification: if let w = lookup(el) { send(.moved(w.id, heldAt: heldAt)) }
        case kAXWindowResizedNotification: if let w = lookup(el) { send(.resized(w.id, heldAt: heldAt)) }
        case kAXWindowMiniaturizedNotification: if let w = lookup(el) { send(.minimized(w.id)) }
        default: break
        }
    }
}

/// True the first time it's asked, on main: whichever of "all answered" and the deadline comes first wins.
@MainActor
final class Once: Sendable {
    private var done = false
    func first() -> Bool { defer { done = true }; return !done }
}

/// AXObserver callback: runs on the main run loop, hands the work to the app's queue.
private func axCallback(_ obs: AXObserver, _ el: AXUIElement, _ name: CFString, _ refcon: UnsafeMutableRawPointer?) {
    guard let refcon else { return }
    let watcher = Unmanaged<AppWatcher>.fromOpaque(refcon).takeUnretainedValue()
    let n = name as String
    nonisolated(unsafe) let element = el
    let heldAt = NSEvent.pressedMouseButtons & 1 != 0 ? Date() : nil
    watcher.queue.async { watcher.handle(n, element, heldAt: heldAt) }
}

/// Watches running apps and reports window changes to `onEvent` on the main thread.
@MainActor
final class WindowTracker {
    private var watchers: [pid_t: AppWatcher] = [:]
    private let onEvent: (TrackerEvent) -> Void
    private var observers: [NSObjectProtocol] = []
    /// The snapshots waiting for each watcher's queued read (see `snapshot`). Touched only on main.
    private var snapshotWaiters: [ObjectIdentifier: [(Collected, DispatchGroup)]] = [:]

    init(onEvent: @escaping (TrackerEvent) -> Void) { self.onEvent = onEvent }

    /// Asks app `pid` for its focused window and reports it as a `.focused` event.
    func askFocus(_ pid: pid_t) {
        guard let w = watchers[pid] else { onEvent(.focused(nil, pid)); return }   // e.g. Kosmonavt itself
        w.queue.async { w.reportFocus() }
    }

    func appWatcher(_ pid: pid_t) -> AppWatcher? { watchers[pid] }

    /// Starts watching every regular app; reports all current windows once as `.existing`.
    func start() {
        stop()
        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil,
                                            queue: .main) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            let pid = app.processIdentifier, bundle = app.bundleIdentifier, regular = app.activationPolicy == .regular
            MainActor.assumeIsolated { if regular { self?.add(pid: pid, bundleID: bundle) } }
        })
        observers.append(center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil,
                                            queue: .main) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            let pid = app.processIdentifier
            MainActor.assumeIsolated {
                self?.watchers.removeValue(forKey: pid)?.stop()
                self?.onEvent(.appTerminated(pid))
            }
        })
        // Switching apps sends no focused-window change: ask the newly active app for its focused window.
        // One that became a regular app after its launch isn't watched yet: start now.
        observers.append(center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil,
                                            queue: .main) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            let pid = app.processIdentifier, bundle = app.bundleIdentifier, regular = app.activationPolicy == .regular
            MainActor.assumeIsolated {
                if regular { self?.add(pid: pid, bundleID: bundle) }
                self?.askFocus(pid)
            }
        })
        for (name, hidden) in [(NSWorkspace.didHideApplicationNotification, true),
                               (NSWorkspace.didUnhideApplicationNotification, false)] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                let pid = app.processIdentifier
                MainActor.assumeIsolated { self?.onEvent(hidden ? .appHidden(pid) : .appUnhidden(pid)) }
            })
        }
        let apps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.processIdentifier != getpid()
        }
        let group = DispatchGroup()
        let collected = Collected()
        for app in apps {
            let w = makeWatcher(pid: app.processIdentifier, bundleID: app.bundleIdentifier)
            let pid = app.processIdentifier
            // Not ready for Accessibility yet: retry like a newly launched app (its windows arrive as `.created`).
            w.queue.async(group: group) {
                if let found = w.tryStart() { collected.add(found) } else { self.begin(w, pid: pid, attempt: 0) }
            }
        }
        // Same deadline idea as snapshot, longer for a cold start: a hung app's windows come later,
        // at the next reconcile.
        let once = Once()
        let finish: @MainActor @Sendable () -> Void = { [weak self] in
            if once.first() { self?.onEvent(.existing(collected.all)) }
        }
        group.notify(queue: .main, execute: finish)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: finish)
    }

    /// Every app's windows now, delivered on main once all apps answered or after 1 s, whichever is first:
    /// a hung app (or one with a backlog of frame changes) is left out rather than holding everyone up.
    /// An app whose last snapshot hasn't run yet (hung, or busy) isn't asked again: this one waits for that read too,
    /// so snapshots don't pile up on its queue.
    func snapshot(_ done: @escaping @MainActor ([(AXWindow, WindowInfo, String?)]) -> Void) {
        let group = DispatchGroup()
        let collected = Collected()
        for w in watchers.values {
            let id = ObjectIdentifier(w)
            group.enter()   // left when that app's read arrives (its block always runs; a stopped watcher reads none)
            if snapshotWaiters[id] != nil { snapshotWaiters[id]?.append((collected, group)); continue }
            snapshotWaiters[id] = [(collected, group)]
            w.queue.async {
                let found = w.snapshot()
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        for (c, g) in self.snapshotWaiters.removeValue(forKey: id) ?? [] { c.add(found); g.leave() }
                        withExtendedLifetime(w) {}   // its identifier can't be reused before its entry is gone
                    }
                }
            }
        }
        let once = Once()
        let finish: @MainActor @Sendable () -> Void = { if once.first() { done(collected.all) } }
        group.notify(queue: .main, execute: finish)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: finish)
    }

    func stop() {
        for o in observers { NSWorkspace.shared.notificationCenter.removeObserver(o) }
        observers = []
        for w in watchers.values { w.stop() }
        watchers = [:]
    }

    /// A newly launched (or newly regular) app: its windows arrive as `.created` (some apps need a moment before AX
    /// answers).
    private func add(pid: pid_t, bundleID: String?) {
        guard watchers[pid] == nil, pid != getpid() else { return }
        let w = makeWatcher(pid: pid, bundleID: bundleID)
        begin(w, pid: pid, attempt: 0)
    }

    /// Some apps need a moment after launch before Accessibility answers: try at 0.5, 1, 2, 4 and 8 s.
    private nonisolated func begin(_ w: AppWatcher, pid: pid_t, attempt: Int) {
        let delays = [0.5, 1, 2, 4, 8]
        w.queue.asyncAfter(deadline: .now() + delays[attempt]) {
            guard let found = w.tryStart(lastTry: attempt + 1 == delays.count) else {
                if attempt + 1 < delays.count { self.begin(w, pid: pid, attempt: attempt + 1) }
                else { Log.error("app \(pid): Accessibility never answered; its windows aren't managed") }
                return
            }
            for (win, info, b) in found { w.send(.created(win, info, b)) }
            // Its windows arrive back to front; then the one it really has focused.
            w.reportFocus()
        }
    }

    private func makeWatcher(pid: pid_t, bundleID: String?) -> AppWatcher {
        // The tracker lives as long as the app, so a strong capture is fine.
        let w = AppWatcher(pid: pid, bundleID: bundleID) { ev in
            DispatchQueue.main.async { MainActor.assumeIsolated { self.onEvent(ev) } }
        }
        watchers[pid] = w
        return w
    }
}

/// Thread-safe collector for the start-up window list.
private final class Collected: Sendable {
    private let items = Mutex<[(AXWindow, WindowInfo, String?)]>([])
    func add(_ more: [(AXWindow, WindowInfo, String?)]) { items.withLock { $0 += more } }
    var all: [(AXWindow, WindowInfo, String?)] { items.withLock { $0 } }
}
