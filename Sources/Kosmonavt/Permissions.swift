import ApplicationServices
import Foundation

enum Permissions {
    /// True when Kosmonavt may use Accessibility.
    static func isTrusted() -> Bool { AXIsProcessTrusted() }

    /// Shows macOS's prompt that opens the Accessibility (Privacy & Security) pane.
    static func prompt() {
        let key = "AXTrustedCheckOptionPrompt" as CFString
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    /// "Displays have separate Spaces" (Mission Control): Kosmonavt needs it on.
    static func separateSpaces() -> Bool {
        UserDefaults(suiteName: "com.apple.spaces")?.object(forKey: "spans-displays") as? Bool != true
    }
}
