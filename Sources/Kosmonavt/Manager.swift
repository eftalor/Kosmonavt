import AppKit
import KosmonavtCore

struct SpaceKey: Hashable, Sendable, CustomStringConvertible {
    let display: String
    let space: UInt64
    var description: String { "\(display.prefix(8))/\(space)" }
}

/// Keeps one layout tree per (screen, Space) and applies its frames. Everything here runs on main;
/// AX calls go to each app's queue.
@MainActor
final class Manager {
    var gap: CGFloat = 8
    var floatBundleIDs: Set<String> = ["local.minideck", "com.apple.systempreferences", "com.apple.ActivityMonitor"]
    static let minSize = CGSize(width: 400, height: 300)

    private(set) var trees: [SpaceKey: LayoutTree] = [:]
    private var windows: [CGWindowID: AXWindow] = [:]       // managed windows
    private var keyOf: [CGWindowID: SpaceKey] = [:]
    private var fixedSize: Set<CGWindowID> = []              // refused their tile's size; not re-applied
    private var focused: CGWindowID?
    private var running = false
    private lazy var tracker = WindowTracker { [weak self] in self?.handle($0) }
    private let isActive: () -> Bool

    init(isActive: @escaping () -> Bool) {
        self.isActive = isActive
        NotificationCenter.default.addObserver(forName: .kosmonavtPausedChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
    }

    func isManaged(_ id: CGWindowID) -> Bool { windows[id] != nil }

    /// Starts or stops managing to match pause, permission and the Spaces setting.
    func update() {
        let shouldRun = isActive()
        guard shouldRun != running else { return }
        running = shouldRun
        trees = [:]; windows = [:]; keyOf = [:]; fixedSize = []; focused = nil
        if running {
            Log.info("managing")
            tracker.start()
        } else {
            Log.info("not managing")
            tracker.stop()
        }
    }

    // MARK: - Events

    private func handle(_ ev: TrackerEvent) {
        guard running else { return }
        switch ev {
        case .existing(let all):
            // Adopt in on-screen order: left to right, then top to bottom.
            let sorted = all.sorted { ($0.1.frame.minX, $0.1.frame.minY) < ($1.1.frame.minX, $1.1.frame.minY) }
            var touched: Set<SpaceKey> = []
            for (w, info, bundle) in sorted {
                if let key = adopt(w, info, bundle, target: nil) { touched.insert(key) }
            }
            Log.info("adopted \(windows.count) windows on \(touched.count) screens")
            for key in touched { retile(key) }
        case .created(let w, let info, let bundle):
            Log.info("created \(w.id)")
            guard windows[w.id] == nil else { return }
            let key = placeKey(info)
            let target: CGWindowID? = key.flatMap { k in
                (trees[k]?.windows.count ?? 0) >= 4 ? nil : (focused.flatMap { keyOf[$0] == k ? $0 : nil })
            }
            if let k = adopt(w, info, bundle, target: target) {
                focused = w.id   // new windows take focus before we hear they exist
                retile(k)
            }
        case .destroyed(let id), .minimized(let id):
            remove(id)
        case .appTerminated(let pid):
            for (id, w) in windows where w.app == pid { remove(id) }
        case .focused(let id):
            if windows[id] != nil { focused = id }
        case .moved, .resized:
            break   // drag and resize handling comes in Phase 2
        }
    }

    /// The screen and Space a window is on, if it's on exactly one Space that's showing now.
    private func placeKey(_ info: WindowInfo) -> SpaceKey? {
        guard let screen = Screens.containing(info.frame, in: Screens.current()) else { return nil }
        guard let active = Private.activeSpace(forDisplay: screen.uuid) else { return nil }
        return SpaceKey(display: screen.uuid, space: active)
    }

    private func manageable(_ w: AXWindow, _ info: WindowInfo, _ bundle: String?) -> Bool {
        guard info.standard, info.resizable, !info.minimized, !info.fullScreen else { return false }
        if let bundle, floatBundleIDs.contains(bundle) { return false }
        return info.frame.width >= Self.minSize.width && info.frame.height >= Self.minSize.height
    }

    /// Adds a window to its Space's tree; returns the key, or nil if it floats.
    @discardableResult
    private func adopt(_ w: AXWindow, _ info: WindowInfo, _ bundle: String?, target: CGWindowID?) -> SpaceKey? {
        guard windows[w.id] == nil else { return nil }
        guard manageable(w, info, bundle), let key = placeKey(info) else {
            Log.info("float \(w.id) std=\(info.standard) rsz=\(info.resizable) min=\(info.minimized) full=\(info.fullScreen) size=\(info.frame.size)")
            return nil
        }
        let spaces = Private.spaces(ofWindow: w.id)
        // A brand-new window isn't on any Space yet for a moment; it opens on the one showing.
        guard spaces.isEmpty || spaces == [key.space] else {   // other Space (Task 5) or all Spaces: leave it
            Log.info("skip \(w.id) spaces=\(spaces) showing=\(key.space)")
            return nil
        }
        guard let screen = Screens.current().first(where: { $0.uuid == key.display }) else { return nil }
        trees[key, default: LayoutTree()].insert(w.id, splitting: target, side: nil, area: screen.usable)
        windows[w.id] = w
        keyOf[w.id] = key
        Log.info("tile \(w.id) on \(key)")
        return key
    }

    private func remove(_ id: CGWindowID) {
        guard let key = keyOf.removeValue(forKey: id) else { return }
        windows[id] = nil
        fixedSize.remove(id)
        if focused == id { focused = nil }
        trees[key]?.remove(id)
        if trees[key]?.isEmpty == true { trees[key] = nil }
        Log.info("untile \(id) on \(key)")
        retile(key)
    }

    // MARK: - Applying frames

    /// Applies the tree's frames to its windows, each app on its own queue. Only for a Space that's showing.
    func retile(_ key: SpaceKey, treeChanged: Bool = true) {
        guard running, let tree = trees[key],
              Private.activeSpace(forDisplay: key.display) == key.space,
              let screen = Screens.current().first(where: { $0.uuid == key.display }) else { return }
        if treeChanged { for id in tree.windows { fixedSize.remove(id) } }   // try every size again
        let frames = tree.frames(in: screen.usable, gap: gap)
        var byApp: [pid_t: [(AXWindow, CGRect)]] = [:]
        for (id, f) in frames where !fixedSize.contains(id) {
            if let w = windows[id] { byApp[w.app, default: []].append((w, f)) }
        }
        for (pid, items) in byApp {
            guard let queue = tracker.appWatcher(pid)?.queue else { continue }
            queue.async {
                var refused: [CGWindowID] = []
                for (w, target) in items {
                    if let now = w.frame(), Self.close(now, target) { continue }
                    w.setFrame(target)
                    if let after = w.frame(), !Self.close(after.size, target.size) { refused.append(w.id) }
                }
                guard !refused.isEmpty else { return }
                let ids = refused
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        for id in ids { self.fixedSize.insert(id); Log.info("fixed size \(id)") }
                    }
                }
            }
        }
    }

    nonisolated private static func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 1 && abs(a.minY - b.minY) <= 1 && close(a.size, b.size)
    }

    nonisolated private static func close(_ a: CGSize, _ b: CGSize) -> Bool {
        abs(a.width - b.width) <= 1 && abs(a.height - b.height) <= 1
    }
}
