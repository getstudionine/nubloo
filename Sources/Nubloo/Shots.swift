import AppKit
import NublooCore
import Metal

/// `Nubloo --shots <folder>`: draws every kind of sky to PNG files and prints what each costs. No window is opened.
enum Shots {
    static func run(_ folder: String) throws {
        let r = try Renderer(), w = 1920, h = 1080
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Renderer.format, width: w, height: h, mipmapped: false)
        d.usage = [.renderTarget]; d.storageMode = .shared
        let t = r.device.makeTexture(descriptor: d)!
        func moment(_ e: Double, _ hour: Double, cloud: Double = 0.25, rain: Double = 0, snow: Double = 0, fog: Double = 0) -> Moment {
            Moment(sun: .init(elevation: e, hourAngle: hour), moonPhase: 0.42, cloud: cloud, rain: rain, snow: snow, fog: fog)
        }
        let all: [(String, SceneKind, Moment, Float)] = [
            ("dawn", .sky, moment(1, -95, cloud: 0.4), 0), ("noon", .sky, moment(48, 5, cloud: 0.35), 0),
            ("sunset", .sky, moment(-1, 95, cloud: 0.45), 0), ("dusk", .sky, moment(-6, 105, cloud: 0.2), 0),
            ("night", .sky, moment(-40, 170, cloud: 0.1), 0), ("rain", .sky, moment(20, 40, cloud: 0.95, rain: 0.8), 0),
            ("snow", .sky, moment(12, -30, cloud: 0.9, snow: 0.8), 0), ("fog", .sky, moment(9, -50, cloud: 0.6, fog: 1), 0),
            ("aurora", .aurora, moment(-40, 170), 0), ("aurora-music", .aurora, moment(-40, 170), 1),
        ]
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        for (name, kind, m, music) in all {
            var u = Uniforms(); u.res = .init(Float(w), Float(h), 47, 1); u.scene = .init(0, Float(kind.rawValue), 1, 0)
            m.fill(&u, aspect: Double(w) / Double(h)); u.extra.y = 3.7; u.music = .init(music, 1, 0.35, 0.2)
            u.setGlass([(CGRect(x: 70, y: 90, width: 344, height: 164), 26), (CGRect(x: 70, y: 278, width: 164, height: 164), 82)])
            var costs: [Double] = []
            for _ in 0..<12 { r.draw(u, into: t, wait: true); costs.append(r.lastCost) }
            var bytes = [UInt8](repeating: 0, count: w * h * 4)
            t.getBytes(&bytes, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
            let ctx = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
            try NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
                .write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
            print(name.padding(toLength: 14, withPad: " ", startingAt: 0), String(format: "%.2f ms", costs.sorted()[6]))
        }
        for wall in Wall.all where !wall.tint.isEmpty {
            var u = Uniforms(); u.res = .init(Float(w), Float(h), 47, 1); u.scene = .init(0, Float(wall.kind.rawValue), 1, 0); u.setTint(from: [], to: wall.tint)
            var costs: [Double] = []
            for _ in 0..<8 { r.draw(u, into: t, wait: true); costs.append(r.lastCost) }
            guard let image = r.image(u, width: w, height: h) else { continue }
            try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: folder).appendingPathComponent("wall-\(wall.id).png"))
            print(wall.id.padding(toLength: 14, withPad: " ", startingAt: 0), String(format: "%.2f ms", costs.sorted()[4]))
        }
    }
}

extension Shots {
    /// `Nubloo --pulse <file>`: Pulse on a wallpaper, with made-up music. Listens to nothing.
    @MainActor static func pulse(_ file: String) throws {
        let r = try Renderer(), world = World(renderer: r), w = 1920, h = 1080
        world.sample(Setup.shipped[0])
        var u = Uniforms()
        u.res = .init(Float(w), Float(h), 47, 1); u.scene = .init(0, Float(world.scene.rawValue), 1, 0)
        world.moment.fill(&u, aspect: Double(w) / Double(h))
        u.music = .init(1, 1.0, 0.36, 0.42)
        let levels: [Float] = [1, 0.92, 0.75, 0.55, 0.62, 0.50, 0.42, 0.55, 0.36, 0.44, 0.30, 0.38]
        u.setPulse(Ear.Heard(levels: levels, beat: 0.8), show: 1, strength: 1)
        guard let i = r.image(u, to: world.texture, width: w, height: h) else { return }
        try NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
    }
}
