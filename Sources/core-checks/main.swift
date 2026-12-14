// Runs every check and exits 1 if any failed. Usage: swift run core-checks
import Foundation
nonisolated(unsafe) var failures = 0
nonisolated(unsafe) var total = 0

func check(_ ok: Bool, _ name: String, file: String = #fileID, line: Int = #line) {
    total += 1
    if !ok { failures += 1; print("FAIL \(name) (\(file):\(line))") }
}

func checkEqual<T: Equatable>(_ a: T, _ b: T, _ name: String, file: String = #fileID, line: Int = #line) {
    check(a == b, "\(name): got \(a), expected \(b)", file: file, line: line)
}

runAllChecks()
print("\(total) checks, \(failures) failures")
if failures > 0 { exit(1) }
