import AppKit

/// Calls `onChange` on main after the active Space or the screen setup changes, once things settle (0.3 s).
/// Its argument says whether the screens changed (then every showing layout is re-applied).
@MainActor
final class SpaceWatcher {
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var pending: DispatchWorkItem?
    private var screensChanged = false
    private let onChange: (Bool) -> Void

    init(onChange: @escaping (Bool) -> Void) {
        self.onChange = onChange
        let ws = NSWorkspace.shared.notificationCenter
        observers.append((ws, ws.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil,
                                             queue: .main) { _ in MainActor.assumeIsolated { self.changed(screens: false) } }))
        let nc = NotificationCenter.default
        observers.append((nc, nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil,
                                             queue: .main) { _ in MainActor.assumeIsolated { self.changed(screens: true) } }))
    }

    /// Several notifications arrive together (one per display); one call after they settle.
    private func changed(screens: Bool) {
        if screens { screensChanged = true }
        pending?.cancel()
        let item = DispatchWorkItem {
            MainActor.assumeIsolated {
                let screens = self.screensChanged
                self.screensChanged = false
                self.onChange(screens)
            }
        }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: item)
    }
}
