// Draws the app icon: a low sun over three slow waves of light, on a night tile. Writes icon.png and Resources/AppIcon.icns.
//   swift design/make-icon.swift      (from the project folder)
import AppKit

let space = CGColorSpace(name: CGColorSpace.sRGB)!
func rgb(_ h: Int, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a) }
func gradient(_ a: CGColor, _ b: CGColor) -> CGGradient { CGGradient(colorsSpace: space, colors: [a, b] as CFArray, locations: [0, 1])! }

let c = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 185, cornerHeight: 185, transform: nil)
c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: rgb(0, 0.35)); c.addPath(tile); c.setFillColor(rgb(0x1A1446)); c.fillPath(); c.restoreGState()
c.saveGState(); c.addPath(tile); c.clip()
c.drawLinearGradient(CGGradient(colorsSpace: space, colors: [rgb(0x120E3A), rgb(0x3A2C8C), rgb(0xB65FB4)] as CFArray, locations: [0, 0.5, 1])!, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 330), options: [.drawsAfterEndLocation])

// The sun and its light.
let sun = CGPoint(x: 512, y: 560)
c.drawRadialGradient(gradient(rgb(0xFFB08A, 0.75), rgb(0xFF8FA0, 0)), startCenter: sun, startRadius: 120, endCenter: sun, endRadius: 430, options: [])
c.saveGState(); c.addEllipse(in: CGRect(x: sun.x - 178, y: sun.y - 178, width: 356, height: 356)); c.clip()
c.drawLinearGradient(gradient(rgb(0xFFF1CC), rgb(0xFF9E7A)), start: CGPoint(x: 512, y: sun.y + 178), end: CGPoint(x: 512, y: sun.y - 150), options: [.drawsAfterEndLocation]); c.restoreGState()

// Waves that drift past one another: middle height, swing, where they start, and colours from crest to foot.
let waves: [(y: Double, swing: Double, phase: Double, top: Int, foot: Int)] = [
    (500, 46, 0.4, 0x7C6BF0, 0x4A38B8), (392, 54, 2.5, 0x4BB4E6, 0x2A62C0), (270, 50, 4.4, 0x5FE3CF, 0x1C8FA8),
]
for w in waves {
    let line = CGMutablePath()
    for x in stride(from: 60.0, through: 964, by: 4) {
        let a = (x - 100) / 824 * 2 * .pi, y = w.y + w.swing * sin(a * 0.95 + w.phase) + w.swing * 0.22 * sin(a * 1.9 + w.phase * 2)
        if x == 60 { line.move(to: CGPoint(x: x, y: y)) } else { line.addLine(to: CGPoint(x: x, y: y)) }
    }
    let body = line.mutableCopy()!; body.addLine(to: CGPoint(x: 964, y: 60)); body.addLine(to: CGPoint(x: 60, y: 60)); body.closeSubpath()
    c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: 14), blur: 40, color: rgb(0x120E3A, 0.40)); c.addPath(body); c.setFillColor(rgb(w.top)); c.fillPath(); c.restoreGState()
    c.saveGState(); c.addPath(body); c.clip()
    c.drawLinearGradient(gradient(rgb(w.top), rgb(w.foot)), start: CGPoint(x: 512, y: w.y + 50), end: CGPoint(x: 512, y: w.y - 210), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    c.addPath(line); c.setStrokeColor(rgb(0xFFFFFF, 0.42)); c.setLineWidth(9); c.strokePath(); c.restoreGState()
}
c.restoreGState()
let icon = c.makeImage()!

func png(_ size: Int) -> Data {
    let x = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    x.interpolationQuality = .high; x.draw(icon, in: CGRect(x: 0, y: 0, width: size, height: size))
    return NSBitmapImageRep(cgImage: x.makeImage()!).representation(using: .png, properties: [:])!
}
try png(1024).write(to: URL(fileURLWithPath: "design/icon.png"))
let set = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for s in [16, 32, 128, 256, 512] {
    try png(s).write(to: set.appendingPathComponent("icon_\(s)x\(s).png")); try png(s * 2).write(to: set.appendingPathComponent("icon_\(s)x\(s)@2x.png"))
}
let tool = Process(); tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil"); tool.arguments = ["-c", "icns", set.path, "-o", "Resources/AppIcon.icns"]
try tool.run(); tool.waitUntilExit(); try FileManager.default.removeItem(at: set); exit(tool.terminationStatus)
