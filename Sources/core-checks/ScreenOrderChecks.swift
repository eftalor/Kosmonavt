import CoreGraphics
import KosmonavtCore

func screenOrderChecks() {
    let a = (id: "A", frame: CGRect(x: 0, y: 0, width: 1000, height: 600))
    let b = (id: "B", frame: CGRect(x: 1000, y: 0, width: 1000, height: 600))
    checkEqual(ScreenOrder.leftToRight([b, a]), ["A", "B"], "side by side: left to right")
    checkEqual(ScreenOrder.next(from: "A", toward: .right, in: [a, b]), "B", "right of A is B")
    checkEqual(ScreenOrder.next(from: "A", toward: .left, in: [a, b]), nil, "nothing left of A")
    checkEqual(ScreenOrder.next(from: "B", toward: .left, in: [a, b]), "A", "left of B is A")
    checkEqual(ScreenOrder.next(from: "Z", toward: .left, in: [a, b]), nil, "unknown screen")

    // Built-in below and left of two externals.
    let builtIn = (id: "I", frame: CGRect(x: -500, y: 600, width: 800, height: 500))
    checkEqual(ScreenOrder.next(from: "I", toward: .right, in: [a, b, builtIn]), "A", "right of built-in: nearest by centre")
    checkEqual(ScreenOrder.next(from: "A", toward: .bottom, in: [a, b, builtIn]), "I", "below A is the built-in")
    checkEqual(ScreenOrder.leftToRight([a, b, builtIn]), ["I", "A", "B"], "three screens left to right")
    let stacked = (id: "S", frame: CGRect(x: 0, y: -600, width: 1000, height: 600))
    checkEqual(ScreenOrder.leftToRight([a, stacked]), ["S", "A"], "same minX: top first")
}
