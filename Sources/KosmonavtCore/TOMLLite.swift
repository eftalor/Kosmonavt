import Foundation

/// The little of TOML Kosmonavt's config needs: comments, `[table]` / `[a.b]` headers, and
/// `key = "string" | number | true/false | ["strings"]`, with bare or quoted keys. One value per line.
public enum TOMLValue: Sendable, Equatable { case string(String), number(Double), bool(Bool), strings([String]) }

public struct TOMLEntry: Sendable, Equatable {
    public let path: String      // "border.width"; a top-level key has no dot
    public let value: TOMLValue
    public let line: Int
}

public enum TOMLLite {
    public static func parse(_ text: String) throws(ConfigError) -> [TOMLEntry] {
        var out: [TOMLEntry] = []
        var table = ""
        // Files from other editors: Windows line endings, a byte-order mark, TextEdit's smart quotes.
        let text = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{FEFF}", with: "")
            .replacingOccurrences(of: "\u{201C}", with: "\"").replacingOccurrences(of: "\u{201D}", with: "\"")
        for (i, raw) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let n = i + 1
            let line = stripComment(String(raw)).trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if line.hasPrefix("[") {
                guard line.hasSuffix("]"), line.count > 2 else { throw ConfigError(line: n, message: "a table header needs [name]") }
                table = String(line.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
                continue
            }
            guard let eq = indexOfEquals(line) else { throw ConfigError(line: n, message: "expected key = value") }
            var key = String(line[..<eq]).trimmingCharacters(in: .whitespaces)
            let rest = String(line[line.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
            if key.hasPrefix("\""), key.hasSuffix("\""), key.count >= 2 { key = String(key.dropFirst().dropLast()) }
            guard !key.isEmpty else { throw ConfigError(line: n, message: "missing key") }
            guard let value = parseValue(rest) else { throw ConfigError(line: n, message: "can't read the value of \(key)") }
            out.append(TOMLEntry(path: table.isEmpty ? key : "\(table).\(key)", value: value, line: n))
        }
        return out
    }

    /// Drops a `#` comment that isn't inside a string.
    private static func stripComment(_ s: String) -> String {
        var inString = false
        for (i, c) in s.enumerated() {
            if c == "\"" { inString.toggle() }
            if c == "#", !inString { return String(s.prefix(i)) }
        }
        return s
    }

    private static func indexOfEquals(_ s: String) -> String.Index? {
        var inString = false
        for i in s.indices {
            if s[i] == "\"" { inString.toggle() }
            if s[i] == "=", !inString { return i }
        }
        return nil
    }

    private static func parseValue(_ s: String) -> TOMLValue? {
        if s == "true" { return .bool(true) }
        if s == "false" { return .bool(false) }
        if let str = quoted(s) { return .string(str) }
        if s.hasPrefix("["), s.hasSuffix("]") {
            let inner = s.dropFirst().dropLast().trimmingCharacters(in: .whitespaces)
            if inner.isEmpty { return .strings([]) }
            var items: [String] = []
            for part in inner.split(separator: ",", omittingEmptySubsequences: false) {
                let p = part.trimmingCharacters(in: .whitespaces)
                if p.isEmpty { continue }   // a trailing comma
                guard let str = quoted(p) else { return nil }
                items.append(str)
            }
            return .strings(items)
        }
        if let d = Double(s) { return .number(d) }
        return nil
    }

    private static func quoted(_ s: String) -> String? {
        guard s.count >= 2, s.hasPrefix("\""), s.hasSuffix("\"") else { return nil }
        let inner = s.dropFirst().dropLast()
        return inner.contains("\"") ? nil : String(inner)
    }
}
