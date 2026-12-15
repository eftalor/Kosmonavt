import AppKit
import KosmonavtCore

extension Notification.Name {
    static let kosmonavtPausedChanged = Notification.Name("kosmonavtPausedChanged")
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    let configFile = ConfigFile()
    private var trustTimer: Timer?
    private(set) var trusted = false
    private var manager: Manager!

    /// Paused by the user: nothing is moved. Other parts watch `.kosmonavtPausedChanged`.
    var paused = false {
        didSet {
            guard paused != oldValue else { return }
            Log.info(paused ? "paused" : "resumed")
            statusItem?.button?.appearsDisabled = paused   // dimmed helmet: nothing is being moved
            NotificationCenter.default.post(name: .kosmonavtPausedChanged, object: nil)
        }
    }

    /// True when Kosmonavt may move windows right now.
    var active: Bool { trusted && !paused && Permissions.separateSpaces() }

    func applicationDidFinishLaunching(_ note: Notification) {
        Log.info("launch \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? "dev")")
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = MenuBarIcon.make()
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        trusted = Permissions.isTrusted()
        Log.info("trusted=\(trusted) separateSpaces=\(Permissions.separateSpaces())")
        if !trusted { Permissions.prompt() }
        manager = Manager { [unowned self] in self.active }
        configFile.load()
        applyConfig()
        manager.onScreenModesChanged = { [unowned self] modes in self.configFile.writeScreens(modes) }
        manager.update()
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

    /// Gap, float list and shortcuts from the config; a bad shortcut keeps its default.
    private func applyConfig() {
        let c = configFile.config
        manager.gap = c.gap
        manager.floatBundleIDs = Set(c.float)
        manager.loadScreenModes(c.screens)
        let (keys, bad) = Action.bindings(from: c.shortcuts)
        for name in bad { Log.error("config: shortcut \(name) not understood; keeping the default") }
        HotKeys.register(keys) { [unowned self] action in self.hotKey(action) }
    }

    @objc private func openConfig() { configFile.open() }
    @objc private func pickScreenMode(_ sender: NSMenuItem) {
        guard let pair = sender.representedObject as? [String], pair.count == 2, let mode = ScreenMode(rawValue: pair[1]) else { return }
        manager.setScreenMode(mode, for: pair[0])
    }
    @objc private func reloadConfig() {
        guard configFile.load() else { return }
        applyConfig()
        manager.retileAll()
    }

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
        // One entry per screen, with Tile / Free.
        for s in Screens.current() {
            let entry = NSMenuItem(title: s.name.isEmpty ? String(s.uuid.prefix(8)) : s.name, action: nil, keyEquivalent: "")
            let sub = NSMenu()
            for mode in [ScreenMode.tile, .free] {
                let i = item(mode == .tile ? "Tile" : "Free", #selector(pickScreenMode(_:)))
                i.representedObject = [s.uuid, mode.rawValue]
                i.state = (manager.isFree(s.uuid) ? ScreenMode.free : .tile) == mode ? .on : .off
                sub.addItem(i)
            }
            entry.submenu = sub
            menu.addItem(entry)
        }
        menu.addItem(.separator())
        if let e = configFile.error {
            let warn = NSMenuItem(title: "Config error, line \(e.line): \(e.message)", action: nil, keyEquivalent: "")
            warn.isEnabled = false
            menu.addItem(warn)
        }
        menu.addItem(item("Open Config", #selector(openConfig)))
        menu.addItem(item("Reload Config", #selector(reloadConfig)))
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
