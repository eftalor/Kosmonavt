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
    static func current() -> [ScreenInfo] {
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
