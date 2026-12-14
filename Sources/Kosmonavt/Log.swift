import Foundation

/// Appends to ~/Library/Logs/Kosmonavt.log. Never log window titles.
enum Log {
    private static let queue = DispatchQueue(label: "kosmonavt.log")
    private static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/Kosmonavt.log")
    private static let stamp: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"; return f
    }()

    static func info(_ s: String) { write("    \(s)") }
    static func error(_ s: String) { write("ERR \(s)") }

    private static func write(_ s: String) {
        queue.async {
            let line = "\(stamp.string(from: Date())) \(s)\n"
            if let h = try? FileHandle(forWritingTo: url) {
                h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close()
            } else {
                try? Data(line.utf8).write(to: url)
            }
        }
    }
}
