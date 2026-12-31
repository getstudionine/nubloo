import AppKit
import SwiftUI

/// Where a widget is on the wallpaper it stands on, in points from the wallpaper's top left.
struct Stage: Equatable {
    var size: CGSize, origin: CGPoint
    /// The main screen, whose wallpaper also runs under the menu bar and the Dock.
    static var desktop: Stage {
        guard let s = NSScreen.screens.first else { return Stage(size: CGSize(width: 1440, height: 900), origin: .zero) }
        return Stage(size: s.frame.size, origin: CGPoint(x: s.visibleFrame.minX - s.frame.minX, y: s.frame.maxY - s.visibleFrame.maxY))
    }
}

/// Everything above the lone peak, in a widget's own points: what is left of a clock that stands behind the mountain.
struct Summit: Shape {
    let stage: Stage, at: CGPoint
    /// The same sum as `peak` in Shaders. Heights are parts of the screen's height.
    static func height(_ x: Double, aspect: Double) -> Double {
        func smooth(_ a: Double, _ b: Double, _ v: Double) -> Double { let t = min(max((v - a) / (b - a), 0), 1); return t * t * (3 - 2 * t) }
        let d = x - aspect * 0.5, a = abs(d)
        return 0.25 + 0.36 * exp(-max(a - 0.036, 0) * 2.7) + smooth(0.03, 0.22, a) * (0.0050 * sin(d * 23 + 1) + 0.0028 * sin(d * 61)) + 0.0035 * cos(d * 88) * smooth(0.05, 0, a)
    }
    func path(in r: CGRect) -> Path {
        var p = Path(); let h = stage.size.height, aspect = stage.size.width / h
        p.move(to: CGPoint(x: r.minX, y: r.minY - 40))
        for x in stride(from: r.minX, through: r.maxX, by: 2) {
            let y = (1 - Self.height((stage.origin.x + at.x + x) / h, aspect: aspect)) * h - stage.origin.y - at.y
            p.addLine(to: CGPoint(x: x, y: max(y, r.minY - 40)))
        }
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY - 40)); p.closeSubpath(); return p
    }
}
