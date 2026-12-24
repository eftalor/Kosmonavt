import CoreGraphics
import Foundation
import KosmonavtCore

/// A window that moved when the button was already up: a quick throw, or something else?
func mousePressChecks() {
    let up = Date(timeIntervalSinceReferenceDate: 1000)
    func thrown(_ window: WindowKey = 1, to: CGPoint, after: TimeInterval = 0.015) -> Date? {
        var press = MousePress(on: 1, from: CGPoint(x: 100, y: 50))
        press.released(at: up, to: to)
        return press.thrown(window, now: up.addingTimeInterval(after))
    }
    let far = CGPoint(x: 160, y: 70)
    checkEqual(thrown(to: far), up, "throw: pressed on the window, moved, just released")
    checkEqual(thrown(to: CGPoint(x: 100, y: 20)), up, "throw: straight up")
    checkEqual(thrown(to: CGPoint(x: 100, y: 50)), nil, "throw: a double-click or the green button")
    checkEqual(thrown(to: CGPoint(x: 104, y: 53)), nil, "throw: a click by an unsteady hand")
    checkEqual(thrown(2, to: far), nil, "throw: another window moved")
    checkEqual(thrown(to: far, after: 2), nil, "throw: the window moved by itself, long after")
    checkEqual(MousePress(on: 1, from: far).thrown(1, now: up), nil, "throw: not released yet")
}
