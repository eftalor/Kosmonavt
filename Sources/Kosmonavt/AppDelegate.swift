import AppKit
import ServiceManagement
import KosmonavtCore

extension Notification.Name {
    static let kosmonavtPausedChanged = Notification.Name("kosmonavtPausedChanged")
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    let configFile = ConfigFile()
    private var badShortcuts: [String] = []
    private var keys: [Action: KeyCombo] = [:]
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
        manager.onBorderToggled = { [unowned self] on in self.configFile.writeBorder(on) }
        manager.update()
        // macOS announces changes to the Accessibility list; the answer can lag the notice a little, so look
        // again shortly after. A slow timer stays as a fallback.
        DistributedNotificationCenter.default().addObserver(forName: .init("com.apple.accessibility.api"), object: nil,
                                                            queue: .main) { _ in
            MainActor.assumeIsolated {
                self.recheckTrust()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { MainActor.assumeIsolated { self.recheckTrust() } }
            }
        }
        trustTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { _ in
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

    @objc private func logWindows() { Debug.logWindows { [weak self] in self?.manager.tracker.appWatcher($0)?.queue } }

    /// Gap, float list and shortcuts from the config; a bad shortcut keeps its default.
    private func applyConfig() {
        let c = configFile.config
        manager.gap = c.gap
        manager.floatBundleIDs = Set(c.float)
        manager.borderStyle = c.border
        manager.loadScreenModes(c.screens)
        let (keys, bad) = Action.bindings(from: c.shortcuts)
        badShortcuts = bad
        self.keys = keys
        for name in bad { Log.error("config: shortcut \(name) not used (not understood, or its keys are taken)") }
        HotKeys.register(keys) { [unowned self] action in self.hotKey(action) }
    }

    @objc private func openConfig() { configFile.open() }
    @objc private func toggleOpenAtLogin() {
        let app = SMAppService.mainApp
        do {
            if app.status == .enabled { try app.unregister() } else { try app.register() }
            Log.info("open at login: \(app.status == .enabled ? "on" : "off")")
        } catch {
            Log.error("open at login: \(error.localizedDescription)")
        }
    }

    @objc private func toggleBorderFromMenu() {
        manager.borderStyle.enabled.toggle()
        configFile.writeBorder(manager.borderStyle.enabled)
    }
    @objc private func toggleScreenModeFromMenu(_ sender: NSMenuItem) {
        guard let uuid = sender.representedObject as? String else { return }
        manager.setScreenMode(manager.isFree(uuid) ? .tile : .free, for: uuid)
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
        let loginItem = item("Open at Login", #selector(toggleOpenAtLogin))
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        let borderItem = item("Focus Border", #selector(toggleBorderFromMenu))
        borderItem.state = manager.borderStyle.enabled ? .on : .off
        menu.addItem(borderItem)
        // One line per screen, its mode on the right ("VA249        Free"); clicking it switches.
        let font = NSFont.menuFont(ofSize: 0)
        let names = Screens.current().map { (s: $0, name: $0.name.isEmpty ? String($0.uuid.prefix(8)) : $0.name) }
        let widest = names.map { ($0.name as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        let tabs = NSMutableParagraphStyle()
        tabs.tabStops = [NSTextTab(textAlignment: .right, location: widest + 70)]
        for (s, name) in names {
            let free = manager.isFree(s.uuid)
            let title = NSMutableAttributedString(string: name + "\t", attributes: [.font: font, .paragraphStyle: tabs])
            title.append(NSAttributedString(string: free ? "Free" : "Tile", attributes: [
                .font: font, .paragraphStyle: tabs, .foregroundColor: NSColor.secondaryLabelColor]))
            let i = item(name, #selector(toggleScreenModeFromMenu(_:)))
            i.attributedTitle = title
            i.representedObject = s.uuid
            i.toolTip = free ? "Free: Kosmonavt leaves this screen alone. Click to tile it." : "Tile: windows tile. Click to leave this screen Free."
            menu.addItem(i)
        }
        menu.addItem(.separator())
        var warnings: [String] = []
        if let e = configFile.error { warnings.append(e.line > 0 ? "Config error, line \(e.line): \(e.message)" : "Config error: \(e.message)") }
        if !badShortcuts.isEmpty { warnings.append("Shortcuts not used: \(badShortcuts.joined(separator: ", "))") }
        for w in warnings {
            let warn = NSMenuItem(title: w, action: nil, keyEquivalent: "")
            warn.isEnabled = false
            menu.addItem(warn)
        }
        menu.addItem(item("Keyboard Shortcuts…", #selector(showShortcuts)))
        menu.addItem(item("Open Config", #selector(openConfig)))
        menu.addItem(loginItem)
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

    @objc private func showShortcuts() { ShortcutsPanel.show(keys) }
    @objc private func grant() { Permissions.prompt() }
    @objc func togglePause() { paused.toggle() }

    /// Pause comes first and never waits on Accessibility (the emergency stop).
    private func hotKey(_ action: Action) {
        if action == .pauseAll { paused.toggle(); return }
        if action == .showShortcuts { ShortcutsPanel.toggle(keys); return }   // works while paused too
        manager.perform(action)
    }
    @objc private func about() {
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(nil)
    }
    @objc private func quit() { NSApp.terminate(nil) }
}
