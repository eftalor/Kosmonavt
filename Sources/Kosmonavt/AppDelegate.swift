import AppKit
import KosmonavtCore

extension Notification.Name {
    static let kosmonavtPausedChanged = Notification.Name("kosmonavtPausedChanged")
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var trustTimer: Timer?
    private(set) var trusted = false
    private var manager: Manager!

    /// Paused by the user: nothing is moved. Other parts watch `.kosmonavtPausedChanged`.
    var paused = false {
        didSet {
            guard paused != oldValue else { return }
            Log.info(paused ? "paused" : "resumed")
            NotificationCenter.default.post(name: .kosmonavtPausedChanged, object: nil)
        }
    }

    /// True when Kosmonavt may move windows right now.
    var active: Bool { trusted && !paused && Permissions.separateSpaces() }

    func applicationDidFinishLaunching(_ note: Notification) {
        Log.info("launch \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? "dev")")
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let img = NSImage(systemSymbolName: "rectangle.split.2x2", accessibilityDescription: "Kosmonavt") {
            statusItem.button?.image = img
        } else {
            statusItem.button?.title = "K"
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        trusted = Permissions.isTrusted()
        Log.info("trusted=\(trusted) separateSpaces=\(Permissions.separateSpaces())")
        if !trusted { Permissions.prompt() }
        manager = Manager { [unowned self] in self.active }
        manager.update()
        HotKeys.register(Action.defaults) { [unowned self] action in self.hotKey(action) }
        trustTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
            MainActor.assumeIsolated { self.recheckTrust() }
        }
    }

    private func recheckTrust() {
        let now = Permissions.isTrusted()
        guard now != trusted else { return }
        trusted = now
        Log.info(now ? "accessibility granted" : "accessibility lost: not managing")
        NotificationCenter.default.post(name: .kosmonavtPausedChanged, object: nil)
    }

    @objc private func logWindows() { Debug.logWindows() }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if !trusted {
            menu.addItem(item("Grant Accessibility…", #selector(grant)))
            menu.addItem(.separator())
        }
        if !Permissions.separateSpaces() {
            let warn = NSMenuItem(title: "Turn on “Displays have separate Spaces” (Desktop & Dock)", action: nil,
                                  keyEquivalent: "")
            warn.isEnabled = false
            menu.addItem(warn)
            menu.addItem(.separator())
        }
        menu.addItem(item(paused ? "Resume" : "Pause", #selector(togglePause)))
        menu.addItem(.separator())
        menu.addItem(item("Log windows", #selector(logWindows)))
        menu.addItem(item("About Kosmonavt", #selector(about)))
        menu.addItem(item("Quit Kosmonavt", #selector(quit)))
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
        i.target = self
        return i
    }

    @objc private func grant() { Permissions.prompt() }
    @objc func togglePause() { paused.toggle() }

    /// Pause comes first and never waits on Accessibility (the emergency stop).
    private func hotKey(_ action: Action) {
        if action == .pauseAll { paused.toggle(); return }
        manager.perform(action)
    }
    @objc private func about() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(nil)
    }
    @objc private func quit() { NSApp.terminate(nil) }
}
