import CoreGraphics

public enum Cover {
    /// Whether one window hides all of a screen's free area (what the menu bar and the Dock leave).
    /// `free` counts up from the main screen's bottom, as AppKit does; `windows` count down from its top, as the window list does.
    public static func hides(free: CGRect, mainHeight: CGFloat, windows: [CGRect]) -> Bool {
        let v = free.insetBy(dx: 4, dy: 4)
        let flipped = CGRect(x: v.minX, y: mainHeight - v.maxY, width: v.width, height: v.height)
        return windows.contains { $0.contains(flipped) }
    }
}
