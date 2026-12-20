import Foundation

/// Appends to ~/Library/Logs/Kosmonavt.log through one open handle. Past 2 MB (at launch, or while running), the log
/// moves to Kosmonavt.old.log (replacing the older one) and a new one starts. Never log window titles.
enum Log {
    private static let queue = DispatchQueue(label: "kosmonavt.log")
    private static let url = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Logs/Kosmonavt.log")
    private static let maxSize = 2_000_000
    private static let stamp: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"; return f
    }()
    /// Touched only on `queue`.
    nonisolated(unsafe) private static var handle: FileHandle?
    /// The log's size as written through `handle`. Touched only on `queue`.
    nonisolated(unsafe) private static var size: UInt64 = 0

    static func info(_ s: String) { write("    \(s)") }
    static func error(_ s: String) { write("ERR \(s)") }

    private static func write(_ s: String) {
        queue.async {
            let data = Data("\(stamp.string(from: Date())) \(s)\n".utf8)
            if handle == nil { handle = open() }
            guard let handle else { return }
            do { try handle.write(contentsOf: data) } catch { try? handle.close(); Self.handle = nil; return }
            size += UInt64(data.count)
            // Grown past the limit while running: the next line opens the log again, which moves this one aside.
            if size > UInt64(maxSize) { try? handle.close(); Self.handle = nil }
        }
    }

    /// Opens the log at its end, first moving a log that grew past `maxSize` aside (on `queue`).
    private static func open() -> FileHandle? {
        let fm = FileManager.default
        if let size = (try? fm.attributesOfItem(atPath: url.path))?[.size] as? Int, size > maxSize {
            let old = url.deletingLastPathComponent().appending(path: "Kosmonavt.old.log")
            try? fm.removeItem(at: old)
            try? fm.moveItem(at: url, to: old)
        }
        if !fm.fileExists(atPath: url.path) { fm.createFile(atPath: url.path, contents: nil) }
        guard let h = try? FileHandle(forWritingTo: url) else { return nil }
        size = (try? h.seekToEnd()) ?? 0
        return h
    }
}
