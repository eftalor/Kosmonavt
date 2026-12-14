import AppKit

/// Calls `onChange` on main after the active Space or the screen setup changes, once things settle (0.3 s).
@MainActor
final class SpaceWatcher {
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var pending: DispatchWorkItem?
    private let onChange: () -> Void

    init(onChange: @escaping () -> Void) {
        self.onChange = onChange
        let ws = NSWorkspace.shared.notificationCenter
        observers.append((ws, ws.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil,
                                             queue: .main) { _ in MainActor.assumeIsolated { self.changed() } }))
        let nc = NotificationCenter.default
        observers.append((nc, nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil,
                                             queue: .main) { _ in MainActor.assumeIsolated { self.changed() } }))
    }

    /// Several notifications arrive together (one per display); one call after they settle.
    private func changed() {
        pending?.cancel()
        let item = DispatchWorkItem { MainActor.assumeIsolated { self.onChange() } }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: item)
    }
}
