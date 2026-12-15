import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

// Private calls that every macOS window manager relies on. Declared by symbol name.
@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ el: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError
@_silgen_name("CGSMainConnectionID")
private func CGSMainConnectionID() -> Int32
@_silgen_name("CGSCopyManagedDisplaySpaces")
private func CGSCopyManagedDisplaySpaces(_ cid: Int32) -> CFArray?
@_silgen_name("CGSCopySpacesForWindows")
private func CGSCopySpacesForWindows(_ cid: Int32, _ mask: Int32, _ windows: CFArray) -> CFArray?

enum Private {
    static func windowID(of el: AXUIElement) -> CGWindowID? {
        var id: CGWindowID = 0
        return _AXUIElementGetWindow(el, &id) == .success && id != 0 ? id : nil
    }

    /// Display UUID → its current Space ID. Needs "Displays have separate Spaces".
    static func activeSpaces() -> [String: UInt64] {
        guard let displays = CGSCopyManagedDisplaySpaces(CGSMainConnectionID()) as? [[String: Any]] else { return [:] }
        var out: [String: UInt64] = [:]
        for d in displays {
            guard let uuid = d["Display Identifier"] as? String,
                  let current = d["Current Space"] as? [String: Any],
                  let id = (current["id64"] ?? current["ManagedSpaceID"]) as? NSNumber else { continue }
            out[uuid] = id.uint64Value
        }
        return out
    }

    static func activeSpace(forDisplay uuid: String) -> UInt64? { activeSpaces()[uuid] }

    /// Display UUID → every Space it has now (they move with a display that's unplugged and replugged).
    static func allSpaces() -> [String: Set<UInt64>] {
        guard let displays = CGSCopyManagedDisplaySpaces(CGSMainConnectionID()) as? [[String: Any]] else { return [:] }
        var out: [String: Set<UInt64>] = [:]
        for d in displays {
            guard let uuid = d["Display Identifier"] as? String, let spaces = d["Spaces"] as? [[String: Any]] else { continue }
            out[uuid] = Set(spaces.compactMap { (($0["id64"] ?? $0["ManagedSpaceID"]) as? NSNumber)?.uint64Value })
        }
        return out
    }

    /// Displays whose showing Space is a macOS full-screen Space (type 4): no tiled window can go there.
    static func fullScreenDisplays() -> Set<String> {
        guard let displays = CGSCopyManagedDisplaySpaces(CGSMainConnectionID()) as? [[String: Any]] else { return [] }
        var out: Set<String> = []
        for d in displays {
            guard let uuid = d["Display Identifier"] as? String, let current = d["Current Space"] as? [String: Any],
                  let type = current["type"] as? NSNumber, type.intValue == 4 else { continue }
            out.insert(uuid)
        }
        return out
    }

    /// Whether the window server still has this window (public CoreGraphics call; no Screen Recording needed).
    static func windowExists(_ id: CGWindowID) -> Bool {
        var value = UnsafeRawPointer(bitPattern: UInt(id))
        guard value != nil, let arr = CFArrayCreate(nil, &value, 1, nil),
              let desc = CGWindowListCreateDescriptionFromArray(arr) as? [[String: Any]] else { return false }
        return !desc.isEmpty
    }

    /// A window's bounds from the window server (top-left origin, like Accessibility), without asking its app.
    static func bounds(of id: CGWindowID) -> CGRect? {
        var value = UnsafeRawPointer(bitPattern: UInt(id))
        guard value != nil, let arr = CFArrayCreate(nil, &value, 1, nil),
              let desc = CGWindowListCreateDescriptionFromArray(arr) as? [[String: Any]],
              let b = desc.first?[kCGWindowBounds as String] as? NSDictionary else { return nil }
        return CGRect(dictionaryRepresentation: b)
    }

    /// The Spaces a window is on (more than one for "all desktops" windows).
    static func spaces(ofWindow id: CGWindowID) -> [UInt64] {
        let arr = [NSNumber(value: id)] as CFArray
        guard let ids = CGSCopySpacesForWindows(CGSMainConnectionID(), 7, arr) as? [NSNumber] else { return [] }
        return ids.map(\.uint64Value)
    }

    /// Frames of the windows the Open and Save Panel Service shows on screen. An app's Open or Save panel is two
    /// windows: the app's own and the service's, drawn over it. Resizing them breaks the panel.
    static func filePanelFrames() -> [CGRect] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return [] }
        return list.compactMap { w in
            guard (w[kCGWindowLayer as String] as? Int) == 0, let pid = w[kCGWindowOwnerPID as String] as? pid_t,
                  NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.apple.appkit.xpc.openAndSavePanelService",
                  let b = w[kCGWindowBounds as String] as? NSDictionary else { return nil }
            return CGRect(dictionaryRepresentation: b)
        }
    }
}
