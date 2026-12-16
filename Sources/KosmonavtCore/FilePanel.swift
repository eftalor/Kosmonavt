/// Open and Save panels. Tiling one breaks it (the panel service draws over the app's window). AppKit names their
/// windows: Accessibility reports `AXIdentifier` "open-panel" or "save-panel", in every app (measured on macOS 27.3:
/// TextEdit's Open panel, a script's Open and Save panels). Matching by position instead took document windows in
/// a tile for panels: a panel's own frame is often a tile's, and the service's window stays listed there after it
/// closes.
public enum FilePanel {
    public static func isPanel(identifier: String?) -> Bool {
        identifier == "open-panel" || identifier == "save-panel"
    }
}
