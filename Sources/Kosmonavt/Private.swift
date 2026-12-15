import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import KosmonavtCore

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
    static func activeSpaces() -> [String: UInt64] { displaySpaces().active }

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
    static func fullScreenDisplays() -> Set<String> { displaySpaces().fullScreen }

    /// Each display's showing Space, and the displays showing a full-screen Space, from one read.
    static func displaySpaces() -> (active: [String: UInt64], fullScreen: Set<String>) {
        guard let displays = CGSCopyManagedDisplaySpaces(CGSMainConnectionID()) as? [[String: Any]] else { return ([:], []) }
        var active: [String: UInt64] = [:]
        var full: Set<String> = []
        for d in displays {
            guard let uuid = d["Display Identifier"] as? String, let current = d["Current Space"] as? [String: Any] else { continue }
            if let id = (current["id64"] ?? current["ManagedSpaceID"]) as? NSNumber { active[uuid] = id.uint64Value }
            if (current["type"] as? NSNumber)?.intValue == 4 { full.insert(uuid) }
        }
        return (active, full)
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

    /// Frames of the Open and Save Panel Service's windows. An app's Open or Save panel is two windows: the app's
    /// own and the service's, drawn over it (listed as off screen on some systems). Resizing them breaks the panel.
    /// The service's processes are looked up once per call, not once per window.
    static func filePanelFrames() -> [CGRect] {
        let service = Set(NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.appkit.xpc.openAndSavePanelService")
            .map(\.processIdentifier))
        guard !service.isEmpty,
              let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return [] }
        let listed = list.compactMap { w -> FilePanel.ListedWindow? in
            guard let pid = w[kCGWindowOwnerPID as String] as? pid_t, service.contains(pid),
                  let layer = w[kCGWindowLayer as String] as? Int,
                  let b = w[kCGWindowBounds as String] as? NSDictionary, let f = CGRect(dictionaryRepresentation: b) else { return nil }
            return FilePanel.ListedWindow(pid: pid, layer: layer, frame: f)
        }
        return FilePanel.frames(listed, service: service)
    }
}
