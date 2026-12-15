import AppKit

/// Calls `onChange` on main after the active Space or the screen setup changes, once things settle (0.3 s).
/// Its argument says whether the screens changed (then every showing layout is re-applied).
@MainActor
final class SpaceWatcher {
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var pending: DispatchWorkItem?
    private var screensChanged = false
    private let onChange: (Bool) -> Void
    private let onSwitch: () -> Void

    /// `onSwitch` runs at once on a Space switch (before things settle), `onChange` once they have.
    init(onSwitch: @escaping () -> Void = {}, onChange: @escaping (Bool) -> Void) {
        self.onChange = onChange
        self.onSwitch = onSwitch
        let ws = NSWorkspace.shared.notificationCenter
        observers.append((ws, ws.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil,
                                             queue: .main) { _ in MainActor.assumeIsolated { self.onSwitch(); self.changed(screens: false) } }))
        let nc = NotificationCenter.default
        observers.append((nc, nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil,
                                             queue: .main) { _ in MainActor.assumeIsolated { self.changed(screens: true) } }))
        // While the screen is locked, apps list no windows and sleeping displays may report their Spaces gone:
        // changes then wait for the unlock, which re-checks everything once apps answer again.
        let dc = DistributedNotificationCenter.default()
        observers.append((dc, dc.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil,
                                             queue: .main) { _ in MainActor.assumeIsolated { self.unlocked() } }))
    }

    static func screenLocked() -> Bool {
        (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    private func unlocked() {
        Log.info("screen unlocked: checking everything")
        Screens.invalidate()
        screensChanged = true
        pending?.cancel()
        let item = DispatchWorkItem { MainActor.assumeIsolated { self.fire() } }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: item)
    }

    private func fire() {
        guard !Self.screenLocked() else { Log.info("screen locked: holding the Space/screen change"); return }
        let screens = screensChanged
        if screens { Screens.invalidate() }   // settled: read them once more
        screensChanged = false
        onChange(screens)
    }

    /// Several notifications arrive together (one per display); one call after they settle.
    private func changed(screens: Bool) {
        if screens { screensChanged = true; Screens.invalidate() }
        pending?.cancel()
        let item = DispatchWorkItem { MainActor.assumeIsolated { self.fire() } }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: item)
    }
}
