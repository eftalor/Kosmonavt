import Carbon
import KosmonavtCore

/// Global shortcuts through Carbon `RegisterEventHotKey`: no event tap, no Input Monitoring permission.
/// The handler runs on the main thread, straight from the event loop.
@MainActor
enum HotKeys {
    private static let signature: OSType = 0x4B53_4D4E   // "KSMN"
    private static var refs: [EventHotKeyRef] = []
    private static var actions: [UInt32: Action] = [:]
    private static var handler: (@MainActor (Action) -> Void)?
    private static var eventHandler: EventHandlerRef?

    /// Registers `bindings` (replacing any earlier ones). A combination another app holds is logged and skipped.
    static func register(_ bindings: [Action: KeyCombo], handler: @escaping @MainActor (Action) -> Void) {
        unregister()
        self.handler = handler
        if eventHandler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            let status = InstallEventHandler(GetEventDispatcherTarget(), hotKeyCallback, 1, &spec, nil, &eventHandler)
            if status != noErr { Log.error("hot keys: event handler not installed (\(status))") }
        }
        // Stable IDs: the order of Action.allCases.
        for (i, action) in Action.allCases.enumerated() {
            guard let combo = bindings[action] else { continue }
            let id = UInt32(i + 1)
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(combo.keyCode, combo.modifiers, EventHotKeyID(signature: signature, id: id),
                                             GetEventDispatcherTarget(), 0, &ref)
            if status == noErr, let ref {
                refs.append(ref)
                actions[id] = action
            } else {
                Log.error("hot key \(action.rawValue) not registered (\(status)): another app may own it")
            }
        }
        Log.info("hot keys: \(actions.count) of \(bindings.count) registered")
    }

    static func unregister() {
        for r in refs { UnregisterEventHotKey(r) }
        refs = []
        actions = [:]
    }

    fileprivate static func fire(_ id: UInt32) {
        guard let action = actions[id] else { return }
        handler?(action)
    }
}

/// Carbon calls this on the main thread for every registered hot key press.
private func hotKeyCallback(_ next: EventHandlerCallRef?, _ event: EventRef?, _ userData: UnsafeMutableRawPointer?) -> OSStatus {
    guard let event else { return OSStatus(eventNotHandledErr) }
    var hotKey = EventHotKeyID()
    let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                   nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKey)
    guard status == noErr, hotKey.signature == 0x4B53_4D4E else { return OSStatus(eventNotHandledErr) }
    let id = hotKey.id
    MainActor.assumeIsolated { HotKeys.fire(id) }
    return noErr
}
