import AppKit
import NublooCore
import Metal
import SwiftUI

/// A whole desktop that goes together: the wallpaper, where the widgets sit, and Cooper's dock in matching colours.
struct Setup {
    var id: String, name: String, line: String
    var scene: SceneKind, time: World.TryTime?, picture: String?
    var look: WidgetLook, places: [(Design, WidgetStyle?, Spot.Across, Spot.Down)]
    /// Only for its picture: the hour on the clock and the colours of the made-up album cover.
    var hour: Int, cover: [RGB]
    /// The dock, as Cooper's SharedLook reads it.
    var cooper: Look

    struct Look: Encodable {
        struct Piece: Encodable { var design: String, palette: String }
        var appearance: String, tint: String, tintOpacity: Double, icons: String, tiles: [Piece], scene: [String]
        init(_ appearance: String, _ tint: String, _ opacity: Double, _ icons: String, _ palette: String, _ designs: [String], _ scene: [String]) {
            self.appearance = appearance; self.tint = tint; tintOpacity = opacity; self.icons = icons
            tiles = designs.map { Piece(design: $0, palette: palette) }; self.scene = scene
        }
    }

    /// What a new Mac starts with.
    static var start: Setup { shipped[0] }

    func widgets(in area: CGSize) -> [WidgetItem] {
        places.map { d, style, across, down in
            var l = look; if let style { l.style = style }
            let p = Spot(across: across, down: down).origin(d.size.points, in: area)
            return WidgetItem(design: d, look: l, x: p.x, y: p.y)
        }
    }

    static let shipped = [
        Setup(id: "northern", name: "Northern", line: "Aurora over a lake", scene: .aurora, time: nil, picture: nil,
              look: WidgetLook(), places: [
                (.sky, nil, .left(36), .top(36)), (.date, .forest, .left(36), .top(216)), (.charge, .forest, .left(216), .top(216)),
                (.vinyl, .forest, .right(36), .top(36)), (.dial, nil, .right(36), .top(216)), (.revs, nil, .right(216), .top(216))],
              hour: 22, cover: [[0.05, 0.35, 0.32], [0.35, 0.95, 0.65]],
              cooper: Look("glass", "#0B3B33", 0.45, "glass", "forest", ["playerCover", "cpuRing", "memoryRing"], ["#0C1D19", "#35D07F"])),
        Setup(id: "golden-hour", name: "Golden Hour", line: "Sunset hills, warm colours", scene: .sky, time: .sunset, picture: nil,
              look: WidgetLook(style: .apricot), places: [
                (.words, .bare, .left(60), .top(50)), (.date, .cream, .right(396), .top(50)), (.cover, nil, .right(36), .top(50)),
                (.monthLeft, .cream, .right(36), .top(230)), (.cell, nil, .right(36), .top(410))],
              hour: 18, cover: [[0.55, 0.20, 0.35], [1.0, 0.70, 0.40]],
              cooper: Look("glass", "#C2571A", 0.22, "original", "apricot", ["playerCover", "weatherNow", "cpuRing"], ["#7A3B5C", "#FFA85A"])),
        Setup(id: "midnight", name: "Midnight", line: "Stars and the real moon, quiet dark colours", scene: .sky, time: .night, picture: nil,
              look: WidgetLook(style: .ocean), places: [
                (.flip, nil, .left(36), .top(36)), (.sky, nil, .left(36), .top(216)), (.moon, .bare, .right(36), .top(36)),
                (.gauges, nil, .left(36), .top(396)), (.playing, nil, .left(36), .top(576))],
              hour: 23, cover: [[0.08, 0.10, 0.28], [0.55, 0.62, 0.95]],
              cooper: Look("dark", "#101D38", 0.55, "graphite", "ocean", ["playerCover", "cpuRing", "disk"], ["#0D0E11", "#1C3157"])),
        Setup(id: "blue-summit", name: "Fuji Evening", line: "A tall clock behind Mount Fuji", scene: .picture, time: nil, picture: Photos.file("fuji-sunset"),
              look: WidgetLook(style: .shade), places: [
                (.tall, nil, .middle(-430), .top(150)), (.month, nil, .left(36), .top(36)), (.weatherNow, nil, .left(36), .top(212)), (.sunrise, nil, .left(36), .top(388))],
              hour: 18, cover: [[0.12, 0.18, 0.42], [0.75, 0.78, 0.95]],
              cooper: Look("glass", "#25386F", 0.4, "glass", "ocean", ["playerCover", "weatherNow", "cpuRing"], ["#15203F", "#8E93C4"])),
        Setup(id: "quiet-lake", name: "Frozen Lake", line: "Frosted hours behind Mount Cook", scene: .picture, time: nil, picture: Photos.file("mount-cook"),
              look: WidgetLook(style: .bare, colour: .white), places: [
                (.frost, nil, .left(260), .top(178)), (.dial, .glass, .left(36), .top(36)), (.month, .glass, .left(36), .top(212)), (.sunrise, .glass, .left(36), .top(388)), (.cell, .glass, .left(36), .top(624))],
              hour: 21, cover: [[0.10, 0.13, 0.14], [0.85, 0.85, 0.82]],
              cooper: Look("dark", "#1A2225", 0.5, "graphite", "night", ["playerCover", "cpuRing", "disk"], ["#101517", "#8F908C"])),
        Setup(id: "crimson", name: "Crimson", line: "Red and black widgets that keep your own picture", scene: .picture, time: nil, picture: Photos.file("vitoria"),
              look: WidgetLook(style: .crimson), places: [
                (.flip, .night, .left(36), .top(36)), (.date, .paper, .left(36), .top(216)), (.revs, .night, .left(216), .top(216)), (.vinyl, nil, .left(36), .top(396)),
                (.month, nil, .right(36), .top(36)), (.weatherNow, .paper, .right(36), .top(216)), (.charge, .night, .right(36), .top(396))],
              hour: 22, cover: [[0.10, 0.03, 0.03], [0.90, 0.16, 0.18]],
              cooper: Look("dark", "#3A0A0E", 0.5, "graphite", "crimson", ["playerCover", "cpuRing", "memoryRing"], ["#120608", "#D8202C"])),
        Setup(id: "frost-web", name: "Frozen Web", line: "Red and black widgets, with room for two of your photos", scene: .picture, time: nil, picture: Photos.file("frost-web"),
              look: WidgetLook(style: .night), places: [
                (.date, .crimson, .left(36), .top(36)), (.hourglass, nil, .left(216), .top(36)), (.photoWide, nil, .left(36), .top(216)), (.cassette, .crimson, .left(36), .top(396)),
                (.photo, nil, .right(36), .top(36)), (.dial, nil, .right(36), .top(216)), (.charge, .crimson, .right(36), .top(396))],
              hour: 22, cover: [[0.10, 0.03, 0.03], [0.90, 0.16, 0.18]],
              cooper: Look("dark", "#3A0A0E", 0.5, "graphite", "crimson", ["playerCover", "cpuRing", "memoryRing"], ["#14181C", "#D8202C"])),
    ]

    /// Those whose picture is on this Mac.
    static var here: [Setup] { let mine = Pictures.all(); return shipped + personal.filter { $0.picture.map(mine.contains) ?? true } }

    /// Pictured only on the maker's Mac: its wallpaper is Wavelogue's, free for personal use and not ours to give away.
    static let personal = [
        Setup(id: "event-horizon", name: "Event Horizon", line: "", scene: .picture, time: nil, picture: "04_EVENT_HORIZON.jpg",
              look: WidgetLook(style: .night), places: [
                (.dial, nil, .left(36), .top(36)), (.memory, nil, .left(216), .top(36)), (.vinyl, nil, .left(36), .top(216)),
                (.processor, nil, .left(36), .top(396)), (.cell, nil, .left(36), .top(576))],
              hour: 21, cover: [[0.12, 0.08, 0.06], [1.0, 0.58, 0.12]],
              cooper: Look("dark", "#1A0E05", 0.4, "graphite", "night", ["playerCover", "cpuRing", "memoryRing"], ["#0D0E11", "#FF9F2E"])),
    ]
}

/// `Nubloo --setups <folder>`: writes each setup's dock as looks.json, and a picture of the whole desktop once
/// Cooper has drawn those docks as dock-<id>.png in the same folder. Sample data only; no window is opened.
@MainActor
enum SetupPictures {
    static func run(_ path: String) throws {
        let folder = URL(fileURLWithPath: path), size = CGSize(width: 1920, height: 1080), scale = 2.0
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        _ = NSApplication.shared
        let all = Setup.here
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        try encoder.encode(Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0.cooper) })).write(to: folder.appendingPathComponent("looks.json"))

        let r = try Renderer(), w = Int(size.width * scale), h = Int(size.height * scale)
        for s in all {
            guard let dock = NSImage(contentsOf: folder.appendingPathComponent("dock-\(s.id).png")) else { print("no dock yet for", s.id); continue }
            let from = sampled(s, r), world = from.world, items = s.widgets(in: size)
            var u = Uniforms(), m = world.moment
            m.moonPhase = 0.42; if s.id == "midnight" { m.sun.hourAngle = 185 }
            m.cloud = s.time == .sunset ? 0.42 : 0.12
            u.res = .init(Float(w), Float(h), 47, Float(scale)); u.scene = .init(0, Float(world.scene.rawValue), 1, 0)
            m.fill(&u, aspect: size.width / size.height); u.extra.y = 3.7; u.extra.w = world.steady ? 1 : 0; u.setTint(from: [], to: world.tint)
            u.setGlass(items.filter { $0.look.style == .glass }.map { ($0.frame, $0.design.corner) })
            guard let ground = r.image(u, to: world.texture, width: w, height: h), let ctx = canvas(w, h) else { continue }
            ctx.draw(ground, in: CGRect(x: 0, y: 0, width: w, height: h)); ctx.scaleBy(x: scale, y: scale)
            for i in items { put(WidgetFace(item: i, from: from, stage: Stage(size: size, origin: .zero)), i.frame, ctx, size.height, scale) }
            let bar = dock.cgImage(forProposedRect: nil, context: nil, hints: nil)!, wide = Double(bar.width) / scale, tall = Double(bar.height) / scale
            ctx.draw(bar, in: CGRect(x: (size.width - wide) / 2, y: 4, width: wide, height: tall))
            try NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent("setup-\(s.id).png"))
            print("drew", s.id)
        }
    }

    static func sampled(_ s: Setup, _ r: Renderer) -> Sources {
        let world = World(renderer: r), stats = Stats(), agenda = Agenda()
        world.sample(s); stats.sample(); agenda.sample(world.now()); return Sources(world: world, stats: stats, agenda: agenda)
    }
    private static func canvas(_ w: Int, _ h: Int) -> CGContext? {
        CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    }
    private static func put(_ face: WidgetFace, _ f: CGRect, _ ctx: CGContext, _ height: Double, _ scale: Double) {
        let r = ImageRenderer(content: face); r.scale = scale
        if let image = r.cgImage { ctx.draw(image, in: CGRect(x: f.minX, y: height - f.maxY, width: f.width, height: f.height)) }
    }

    /// `Nubloo --widgets <file>`: every design three times, in different styles, on one sheet.
    static func sheet(_ file: String) throws {
        _ = NSApplication.shared
        let r = try Renderer(), from = sampled(Setup.shipped[1], r), wide = 1840.0
        var spots: [WidgetItem] = [], x = 24.0, y = 24.0
        let looks = Array(WidgetStyle.allCases)
        for round in 0..<3 {
            for size in WidgetSize.allCases { for (n, d) in Design.allCases.filter({ $0.size == size }).enumerated() {
                let s = d.size.points
                if x + s.width > wide - 24 { x = 24; y += s.height + 16 }
                spots.append(WidgetItem(design: d, look: WidgetLook(style: looks[(n * 3 + round * 4 + (size == .small ? 0 : 2)) % looks.count]), x: x, y: y)); x += s.width + 16
            }
            if x > 24 { x = 24; y += size.points.height + 16 } }
        }
        let size = CGSize(width: wide, height: y + 24)
        var u = Uniforms(), m = from.world.moment; m.cloud = 0.42
        u.res = .init(Float(size.width), Float(size.height), 47, 1); u.scene = .init(0, 0, 1, 0); m.fill(&u, aspect: size.width / size.height); u.extra.y = 3.7
        guard let ground = r.image(u, width: Int(size.width), height: Int(size.height)), let ctx = canvas(Int(size.width), Int(size.height)) else { return }
        ctx.draw(ground, in: CGRect(origin: .zero, size: size))
        for i in spots { put(WidgetFace(item: i, from: from, standIn: true), i.frame, ctx, size.height, 1) }
        try NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
    }
}
