import AppKit
import KosmonavtCore

/// `~/.config/kosmonavt/config.toml`: created with commented defaults if missing, read at launch and on
/// "Reload Config". A file that doesn't parse keeps the last good config; the menu shows the error.
@MainActor
final class ConfigFile {
    static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".config/kosmonavt/config.toml")
    private(set) var config = Config()
    private(set) var error: ConfigError?

    /// Reads the file (creating it first if needed). Returns true when the config may have changed.
    @discardableResult
    func load() -> Bool {
        let fm = FileManager.default
        if !fm.fileExists(atPath: Self.url.path) {
            do {
                try fm.createDirectory(at: Self.url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Config.defaultFileText.write(to: Self.url, atomically: true, encoding: .utf8)
                Log.info("config: created \(Self.url.path)")
            } catch {
                Log.error("config: can't create the file (\(error.localizedDescription)); using defaults")
                return false
            }
        }
        guard let text = try? String(contentsOf: Self.url, encoding: .utf8) else {
            Log.error("config: can't read the file; keeping the last good config")
            return false
        }
        do {
            config = try Config.parse(text)
            error = nil
            for k in config.unknownKeys { Log.info("config: unknown key \(k) (ignored)") }
            Log.info("config: loaded")
            return true
        } catch {
            self.error = error
            Log.error("config: line \(error.line): \(error.message); keeping the last good config")
            return false
        }
    }

    func open() {
        let textEdit = URL(fileURLWithPath: "/System/Applications/TextEdit.app")
        NSWorkspace.shared.open([Self.url], withApplicationAt: textEdit, configuration: NSWorkspace.OpenConfiguration())
    }

    /// Saves Tile/Free per screen: rewrites only the file's `[screens]` table.
    func writeScreens(_ screens: [String: ScreenMode]) {
        config.screens = screens
        let text = (try? String(contentsOf: Self.url, encoding: .utf8)) ?? Config.defaultFileText
        do {
            try Config.replacingScreens(in: text, with: screens).write(to: Self.url, atomically: true, encoding: .utf8)
        } catch {
            Log.error("config: can't save the screens (\(error.localizedDescription))")
        }
    }
}
