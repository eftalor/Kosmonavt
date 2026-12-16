// Lists windows from the window server, for debugging: number, owner, layer, bounds, on screen. Never titles.
// Usage: swift scripts/list-windows.swift [owner-prefix ...]   (default: TextEdit and the Open and Save Panel Service)
import CoreGraphics

let args = Array(CommandLine.arguments.dropFirst())
let owners = args.isEmpty ? ["TextEdit", "Open and Save Panel"] : args
let all = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
for w in all {
    let owner = w[kCGWindowOwnerName as String] as? String ?? ""
    guard owners.contains(where: { owner.hasPrefix($0) }) else { continue }
    let b = w[kCGWindowBounds as String] as? [String: Any] ?? [:]
    let frame = "\(b["X"] ?? 0),\(b["Y"] ?? 0) \(b["Width"] ?? 0)x\(b["Height"] ?? 0)"
    let on = (w[kCGWindowIsOnscreen as String] as? Bool) == true ? "on" : "off"
    print(w[kCGWindowNumber as String] ?? 0, owner, "layer", w[kCGWindowLayer as String] ?? 0, frame, on)
}
