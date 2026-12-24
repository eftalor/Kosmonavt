import AppKit
import KosmonavtCore

/// `~/.config/kosmonavt/config.toml`: created with commented defaults if missing, read at launch and on
/// "Reload Config". A file that doesn't parse keeps the last good config; the menu shows the error.
@MainActor
final class ConfigFile {
    static let url = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: ".config/kosmonavt/config.toml")
    /// Tile/Free per screen and the border on/off: the only file the app writes, so config.toml is never rewritten.
    static let stateURL = url.deletingLastPathComponent().appending(path: "state.toml")
    private var borderSaved: Bool?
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
                config = withState(config)   // as below: the saved screens and border still count
                return false
            }
        }
        guard let text = try? String(contentsOf: Self.url, encoding: .utf8) else {
            error = ConfigError(line: 0, message: "can't read config.toml (save it as UTF-8 text)")
            config = withState(config)   // as below: the saved screens and border still count
            Log.error("config: can't read the file; keeping the last good config")
            return false
        }
        do {
            config = withState(try Config.parse(text))
            error = nil
            for k in config.unknownKeys { Log.info("config: unknown key \(k) (ignored)") }
            Log.info("config: loaded")
            return true
        } catch {
            self.error = error
            config = withState(config)   // the saved screens and border still count with the last good config
            Log.error("config: line \(error.line): \(error.message); keeping the last good config")
            return false
        }
    }

    /// `c` with state.toml applied. `borderSaved` is set only from a state file that parses, so a broken
    /// or deleted one never gets its value from config.toml.
    private func withState(_ c: Config) -> Config {
        guard let s = try? String(contentsOf: Self.stateURL, encoding: .utf8), (try? Config.parse(s)) != nil else {
            borderSaved = nil
            return c
        }
        let applied = Config.applyingState(s, to: c)
        borderSaved = (try? TOMLLite.parse(s))?.contains { $0.path == "border.enabled" } == true ? applied.border.enabled : nil
        return applied
    }

    func open() {
        let textEdit = URL(fileURLWithPath: "/System/Applications/TextEdit.app")
        NSWorkspace.shared.open([Self.url], withApplicationAt: textEdit, configuration: NSWorkspace.OpenConfiguration())
    }

    func writeScreens(_ screens: [String: ScreenMode]) {
        config.screens = screens
        writeState()
    }

    func writeBorder(_ on: Bool) {
        config.border.enabled = on
        borderSaved = on
        writeState()
    }

    /// Writes state.toml whole (following a symlink, for dotfiles setups).
    private func writeState() {
        do {
            try Config.stateText(screens: config.screens, borderEnabled: borderSaved)
                .write(to: Self.stateURL.resolvingSymlinksInPath(), atomically: true, encoding: .utf8)
        } catch {
            Log.error("config: can't save state.toml (\(error.localizedDescription))")
        }
    }
}
