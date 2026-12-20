import AppKit
import ApplicationServices
import KosmonavtCore

/// One window, through Accessibility. Every call has a 0.5 s timeout; never call on the main thread.
///
/// `@unchecked Sendable`: only `AXUIElement` isn't Sendable to the compiler. It's an immutable reference to a UI
/// element in another process (no state of ours behind it, set once in `init`), its retain count is atomic like any
/// CF object's, and every call through it is a message to the app. So a copy can go from main to an app's queue and
/// back. Kosmonavt makes the calls for one app on that app's serial queue, for its own ordering, not for safety.
struct AXWindow: @unchecked Sendable {
    let app: pid_t
    let id: CGWindowID
    let element: AXUIElement

    init?(app: pid_t, element: AXUIElement) {
        AXUIElementSetMessagingTimeout(element, 0.5)
        guard let id = Private.windowID(of: element) else { return nil }
        self.app = app; self.id = id; self.element = element
    }

    /// The app's windows, standard or not.
    static func all(ofApp pid: pid_t) -> [AXWindow] {
        let appEl = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appEl, 0.5)
        guard let els = elements(appEl, kAXWindowsAttribute) else { return [] }
        return els.compactMap { AXWindow(app: pid, element: $0) }
    }

    func frame() -> CGRect? {
        guard let p = Self.value(element, kAXPositionAttribute, .cgPoint),
              let s = Self.value(element, kAXSizeAttribute, .cgSize) else { return nil }
        var pt = CGPoint.zero, sz = CGSize.zero
        guard AXValueGetValue(p, .cgPoint, &pt), AXValueGetValue(s, .cgSize, &sz) else { return nil }
        return CGRect(origin: pt, size: sz)
    }

    /// Position, size, then position again: a window moving to a smaller screen may first refuse the size.
    func setFrame(_ r: CGRect) {
        var pt = r.origin, sz = r.size
        guard let p = AXValueCreate(.cgPoint, &pt), let s = AXValueCreate(.cgSize, &sz) else { return }
        AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, p)
        AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, s)
        AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, p)
    }

    var isStandard: Bool {
        (Self.attr(element, kAXSubroleAttribute) as String?) == (kAXStandardWindowSubrole as String)
    }

    /// An Open or Save panel (AppKit's identifier for their windows).
    var isFilePanel: Bool { FilePanel.isPanel(identifier: Self.attr(element, "AXIdentifier")) }

    var isResizable: Bool {
        var settable: DarwinBoolean = false
        return AXUIElementIsAttributeSettable(element, kAXSizeAttribute as CFString, &settable) == .success && settable.boolValue
    }

    var isMinimized: Bool { (Self.attr(element, kAXMinimizedAttribute) as Bool?) ?? false }
    var isFullScreen: Bool { (Self.attr(element, "AXFullScreen") as Bool?) ?? false }

    func setFullScreen(_ on: Bool) {
        AXUIElementSetAttributeValue(element, "AXFullScreen" as CFString, on as CFBoolean)
    }

    /// Main window, raised, and its app brought to the front through Accessibility: since macOS 14 an app that
    /// isn't active (Kosmonavt never is) may be refused `activate()`, which stays as a second try.
    func focus() {
        AXUIElementSetAttributeValue(element, kAXMainAttribute as CFString, kCFBooleanTrue)
        AXUIElementPerformAction(element, kAXRaiseAction as CFString)
        let appEl = AXUIElementCreateApplication(app)
        AXUIElementSetMessagingTimeout(appEl, 0.5)
        AXUIElementSetAttributeValue(appEl, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        DispatchQueue.main.async { NSRunningApplication(processIdentifier: app)?.activate() }
    }

    /// An attribute bridged to a Swift type (`String`, `Bool`), where `as?` checks the type. Not for CF types
    /// (`AXValue`, `AXUIElement`): a cast to one of those always succeeds, so those have their own readers below.
    static func attr<T>(_ el: AXUIElement, _ name: String) -> T? {
        raw(el, name) as? T
    }

    /// An attribute that's a UI element (an app's focused window), or nil if the app gave something else.
    static func element(_ el: AXUIElement, _ name: String) -> AXUIElement? {
        guard let v = raw(el, name), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }

    /// An attribute that's a list of UI elements (an app's windows); anything else in the list is left out.
    static func elements(_ el: AXUIElement, _ name: String) -> [AXUIElement]? {
        guard let v = raw(el, name), CFGetTypeID(v) == CFArrayGetTypeID() else { return nil }
        return ((v as! CFArray) as [AnyObject]).compactMap {
            CFGetTypeID($0) == AXUIElementGetTypeID() ? ($0 as! AXUIElement) : nil
        }
    }

    /// An attribute that's an `AXValue` of the given type (a position or a size), or nil.
    static func value(_ el: AXUIElement, _ name: String, _ type: AXValueType) -> AXValue? {
        guard let v = raw(el, name), CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
        let value = v as! AXValue
        return AXValueGetType(value) == type ? value : nil
    }

    private static func raw(_ el: AXUIElement, _ name: String) -> CFTypeRef? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success else { return nil }
        return v
    }
}
