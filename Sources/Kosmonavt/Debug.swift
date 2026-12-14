import AppKit

/// "Log windows": per screen and active Space, the standard windows (IDs and app names, never titles).
@MainActor
enum Debug {
    static func logWindows() {
        let screens = Screens.current()
        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .map { (pid: $0.processIdentifier, name: $0.localizedName ?? "?") }
        DispatchQueue.global(qos: .userInitiated).async {
            let active = Private.activeSpaces()
            var lines: [String: [String]] = [:]
            for app in apps {
                for w in AXWindow.all(ofApp: app.pid) where w.isStandard {
                    guard let f = w.frame() else { continue }
                    let screen = Screens.containing(f, in: screens)?.uuid ?? "?"
                    let flags = (w.isMinimized ? " min" : "") + (w.isFullScreen ? " full" : "") + (w.isResizable ? "" : " fixed")
                    lines[screen, default: []].append("  \(w.id) \(app.name) spaces=\(Private.spaces(ofWindow: w.id))\(flags) \(Int(f.minX)),\(Int(f.minY)) \(Int(f.width))x\(Int(f.height))")
                }
            }
            Log.info("windows:")
            for s in screens {
                Log.info(" screen \(s.uuid) active space \(active[s.uuid].map(String.init) ?? "?") usable \(s.usable)")
                for l in lines[s.uuid] ?? [] { Log.info(l) }
            }
            for l in lines["?"] ?? [] { Log.info(" off-screen" + l) }
        }
    }

}
