import CoreGraphics

/// Which windows of the window list belong to an Open or Save panel.
public enum FilePanel {
    public struct ListedWindow: Sendable {
        public let pid: Int32
        public let layer: Int
        public let frame: CGRect
        public init(pid: Int32, layer: Int, frame: CGRect) { self.pid = pid; self.layer = layer; self.frame = frame }
    }

    /// The service's normal windows (layer 0), on screen or not: on some systems its window over a panel is listed
    /// as off screen. Its small parked windows (64x64) are left out.
    public static func frames(_ windows: [ListedWindow], service: Set<Int32>) -> [CGRect] {
        windows.compactMap { w in
            w.layer == 0 && service.contains(w.pid) && w.frame.width >= 100 && w.frame.height >= 100 ? w.frame : nil
        }
    }
}
