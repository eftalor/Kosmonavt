import AppKit

/// "Log windows": per screen and active Space, the standard windows (IDs and app names, never titles).
@MainActor
enum Debug {
    /// Each app is asked on its own queue (`queue(pid)`), like every other Accessibility call; apps Kosmonavt
    /// doesn't watch are skipped. Logged once every app has answered, or after 2 s.
    static func logWindows(queue: (pid_t) -> DispatchQueue?) {
        let screens = Screens.current()
        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { a in queue(a.processIdentifier).map { (pid: a.processIdentifier, name: a.localizedName ?? "?", queue: $0) } }
        let lines = Lines()
        let group = DispatchGroup()
        for app in apps {
            app.queue.async(group: group) {
                for w in AXWindow.all(ofApp: app.pid) where w.isStandard {
                    guard let f = w.frame() else { continue }
                    let screen = Screens.containing(f, in: screens)?.uuid ?? "?"
                    let flags = (w.isMinimized ? " min" : "") + (w.isFullScreen ? " full" : "") + (w.isResizable ? "" : " fixed")
                    lines.add(screen, "  \(w.id) \(app.name) spaces=\(Private.spaces(ofWindow: w.id))\(flags) \(Int(f.minX)),\(Int(f.minY)) \(Int(f.width))x\(Int(f.height))")
                }
            }
        }
        var done = false
        let finish: @MainActor @Sendable () -> Void = {
            guard !done else { return }
            done = true
            let active = Private.activeSpaces()
            let all = lines.all
            Log.info("windows:")
            for s in screens {
                Log.info(" screen \(s.uuid) active space \(active[s.uuid].map(String.init) ?? "?") usable \(s.usable)")
                for l in all[s.uuid] ?? [] { Log.info(l) }
            }
            for l in all["?"] ?? [] { Log.info(" off-screen" + l) }
        }
        group.notify(queue: .main) { MainActor.assumeIsolated { finish() } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { MainActor.assumeIsolated { finish() } }
    }
}

/// Lines per screen, collected from the apps' queues.
private final class Lines: @unchecked Sendable {
    private let lock = NSLock()
    private var byScreen: [String: [String]] = [:]
    func add(_ screen: String, _ line: String) { lock.lock(); byScreen[screen, default: []].append(line); lock.unlock() }
    var all: [String: [String]] { lock.lock(); defer { lock.unlock() }; return byScreen }
}
