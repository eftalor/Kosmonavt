import AppKit

/// A display, in AX coordinates (top-left origin of the primary screen, y down).
struct ScreenInfo: Sendable, Equatable {
    let uuid: String
    let frame: CGRect
    let usable: CGRect   // without the menu bar and Dock
    var name = ""        // NSScreen.localizedName, for the menu
}

@MainActor
enum Screens {
    private static var cached: [ScreenInfo]?
    private static var observer: NSObjectProtocol?

    /// The screens now. Kept until the screen setup changes (the Dock or menu bar moving counts): every window event
    /// asks, and reading them anew each time was the main thread's biggest cost.
    static func current() -> [ScreenInfo] {
        if let cached { return cached }
        if observer == nil {
            observer = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                                              object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { invalidate() }
            }
        }
        let now = read()
        cached = now
        return now
    }

    /// Read again on the next ask (after a screen change, an unlock or a wake).
    static func invalidate() { cached = nil }

    private static func read() -> [ScreenInfo] {
        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return [] }
        func ax(_ r: CGRect) -> CGRect { CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height) }
        return NSScreen.screens.compactMap { s in
            guard let n = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
                  let u = CGDisplayCreateUUIDFromDisplayID(n.uint32Value)?.takeRetainedValue(),
                  let uuid = CFUUIDCreateString(nil, u) as String? else { return nil }
            return ScreenInfo(uuid: uuid, frame: ax(s.frame), usable: ax(s.visibleFrame), name: s.localizedName)
        }
    }

    /// The screen holding most of `r` (by its centre, falling back to the nearest).
    nonisolated static func containing(_ r: CGRect, in screens: [ScreenInfo]) -> ScreenInfo? {
        let c = CGPoint(x: r.midX, y: r.midY)
        return screens.first { $0.frame.contains(c) }
            ?? screens.min { hypot($0.frame.midX - c.x, $0.frame.midY - c.y) < hypot($1.frame.midX - c.x, $1.frame.midY - c.y) }
    }
}
