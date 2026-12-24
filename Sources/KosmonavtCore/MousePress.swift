import CoreGraphics
import Foundation

/// The latest press of the left mouse button. macOS reports a quick throw's move only after the release (10 to 20 ms,
/// seen with Finder), so the button is up by then: this tells such a throw from a window that moved for another reason.
public struct MousePress: Sendable {
    public let window: WindowKey
    public let from: CGPoint
    private var release: (at: Date, to: CGPoint)?

    /// The pointer moves less than this in a click or a double-click by an unsteady hand.
    static let clearMove: CGFloat = 10
    /// How long after the release a move can still be the throw's.
    static let justReleased: TimeInterval = 0.5

    public init(on window: WindowKey, from: CGPoint) {
        self.window = window
        self.from = from
    }

    public mutating func released(at: Date, to: CGPoint) { release = (at, to) }

    /// When the button was released, if `window`, seen to move at `now`, was just thrown: the press was on it and the
    /// pointer clearly moved before the release. Nil for a title bar's double-click, the green button, or an app
    /// moving its own window.
    public func thrown(_ window: WindowKey, now: Date) -> Date? {
        guard let release, window == self.window, now.timeIntervalSince(release.at) <= Self.justReleased,
              hypot(release.to.x - from.x, release.to.y - from.y) >= Self.clearMove else { return nil }
        return release.at
    }
}
