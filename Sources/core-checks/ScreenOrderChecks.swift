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

/// A real three-screen layout (AX coordinates): far-left external, built-in, LG (main).
func screenDirectionChecks() {
    let lg = (id: "LG", frame: CGRect(x: 0, y: 0, width: 1920, height: 1080))
    let builtIn = (id: "IN", frame: CGRect(x: -1710, y: 38, width: 1710, height: 1112))
    let far = (id: "FAR", frame: CGRect(x: -3630, y: -31, width: 1920, height: 1080))
    let all = [lg, builtIn, far]
    checkEqual(ScreenOrder.inDirection(from: "LG", toward: .left, in: all), ["IN", "FAR"], "left of LG: nearest first")
    checkEqual(ScreenOrder.inDirection(from: "LG", toward: .right, in: all), [], "nothing right of LG")
    checkEqual(ScreenOrder.inDirection(from: "FAR", toward: .right, in: all), ["IN", "LG"], "right of FAR: nearest first")
    checkEqual(ScreenOrder.inDirection(from: "IN", toward: .left, in: all), ["FAR"], "left of the built-in")
    checkEqual(ScreenOrder.inDirection(from: "NOPE", toward: .left, in: all), [], "unknown screen: nothing")
    checkEqual(ScreenOrder.next(from: "LG", toward: .left, in: all), "IN", "next is the nearest")
    checkEqual(ScreenOrder.leftToRight(all), ["FAR", "IN", "LG"], "three screens numbered left to right")
}
