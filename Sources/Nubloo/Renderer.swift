import AppKit
import NublooCore
import Metal

enum SceneKind: Int, CaseIterable {
    case sky, aurora, picture, ocean, dunes, space, silk, pines, town, summit, ink
    /// The scenes Nubloo draws itself.
    static let drawn: [SceneKind] = [.sky, .aurora]
    var title: String { ["Sky", "Aurora", "Picture", "Ocean", "Dunes", "Space", "Silk", "Pines", "Town", "Summit", "Ink"][rawValue] }
    var about: String { self == .sky ? "The real sun, moon and weather" : "Northern lights that take the colour of your music" }
}

/// What the shaders are told each frame. Every field is a float4 so that Swift and Metal agree on where it is.
struct Uniforms {
    typealias F = SIMD4<Float>
    var res = F(), zenith = F(), middle = F(), horizon = F(), sunColour = F(), sun = F(), moon = F(), weather = F()
    var music = F(), scene = F(), extra = F()
    var glass = (F(), F(), F(), F(), F(), F(), F(), F(), F(), F(), F(), F(), F(), F(), F(), F())
    var corner = (F(), F(), F(), F())
    var tint = (F(), F(), F(), F(), F(), F())
    var adjust = F(1, 1, 0, 0)
    /// Twelve bands of the music from bass to treble, then how much of Pulse shows, the beat and the strength.
    var pulse = (F(), F(), F(), F())
    mutating func setPulse(_ h: Ear.Heard, show: Double, strength: Double) {
        let l = h.levels
        guard l.count == 12 else { return }
        pulse = (F(l[0], l[1], l[2], l[3]), F(l[4], l[5], l[6], l[7]), F(l[8], l[9], l[10], l[11]), F(Float(show), h.beat, Float(strength), 0))
    }
    static let mostGlass = 16

    /// Three colours for the scene that is leaving and three for the one that is coming.
    mutating func setTint(from a: [F], to b: [F]) {
        withUnsafeMutableBytes(of: &tint) { raw in
            let t = raw.bindMemory(to: F.self)
            for i in 0..<3 { t[i] = i < a.count ? a[i] : F(); t[i + 3] = i < b.count ? b[i] : F() }
        }
    }

    mutating func setGlass(_ panels: [(frame: CGRect, corner: CGFloat)]) {
        let rects = panels.map(\.frame)
        withUnsafeMutableBytes(of: &corner) { raw in
            let c = raw.bindMemory(to: Float.self)
            for (i, p) in panels.prefix(Self.mostGlass).enumerated() { c[i] = Float(p.corner) }
        }
        withUnsafeMutableBytes(of: &glass) { raw in
            let g = raw.bindMemory(to: F.self)
            for (i, r) in rects.prefix(Self.mostGlass).enumerated() {
                g[i] = F(Float(r.minX), Float(r.minY), Float(r.width), Float(r.height))
            }
        }
        scene.w = Float(min(rects.count, Self.mostGlass))
    }
}

/// The sky at a moment: everything the scenes need besides the screen.
struct Moment {
    var sun: SunPosition, moonPhase: Double, southern = false
    var cloud = 0.25, rain = 0.0, snow = 0.0, fog = 0.0, wind = 8.0

    var colours: SkyColours { SkyColours(elevation: sun.elevation, cloud: cloud) }

    func fill(_ u: inout Uniforms, aspect: Double) {
        let c = colours, hill = 0.15
        u.zenith = .init(c.zenith, c.night); u.middle = .init(c.middle, 0); u.horizon = .init(c.horizon, 0); u.sunColour = .init(c.sun, 0)
        // Looking toward the sun's side of the sky: it rises on one edge, sets on the other, and is highest in the middle.
        func x(_ hour: Double) -> Double { aspect * (0.5 + (southern ? -1 : 1) * min(max(hour / 230, -0.42), 0.42)) }
        let y = hill + 0.03 + (sun.elevation >= 0 ? 0.72 * sin(min(sun.elevation, 90) * .pi / 180) : sun.elevation * 0.012)
        u.sun = .init(Float(x(sun.hourAngle)), Float(y), Float(sun.elevation), sun.elevation > -7 ? 1 : 0)
        // The moon trails the sun by its phase. Its height is a gentle arc, not its true one.
        let hour = remainder(sun.hourAngle - moonPhase * 360, 360)
        let up = cos(hour * .pi / 180)
        u.moon = .init(Float(x(hour)), Float(hill + 0.08 + 0.64 * max(0, up)), Float(moonPhase), up > -0.05 ? c.night : 0)
        u.weather = .init(Float(cloud), Float(rain), Float(snow), Float(fog))
        u.extra.x = Float(min(wind, 60))
    }
}

final class Renderer {
    static let format = MTLPixelFormat.bgra8Unorm
    let device: MTLDevice, queue: MTLCommandQueue, pipeline: MTLRenderPipelineState
    private let blank: MTLTexture
    /// Time on the graphics chip for the last frame, in milliseconds.
    private(set) var lastCost = 0.0

    init() throws {
        guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue() else {
            throw NSError(domain: "Nubloo", code: 1, userInfo: [NSLocalizedDescriptionKey: "This Mac has no Metal graphics."])
        }
        device = d; queue = q
        guard let empty = d.makeTexture(descriptor: .texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 1, height: 1, mipmapped: false)) else {
            throw NSError(domain: "Nubloo", code: 2, userInfo: [NSLocalizedDescriptionKey: "There is no graphics memory left."])
        }
        var black: UInt32 = 0xFF00_0000
        empty.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &black, bytesPerRow: 4); blank = empty
        let lib = try d.makeLibrary(source: shaderSource, options: nil)
        let p = MTLRenderPipelineDescriptor()
        p.vertexFunction = lib.makeFunction(name: "vmain"); p.fragmentFunction = lib.makeFunction(name: "fmain")
        p.colorAttachments[0].pixelFormat = Self.format
        pipeline = try d.makeRenderPipelineState(descriptor: p)
    }

    /// Asks the GPU how long each frame took; only for tests, as the answer wakes the app every time.
    var measuring = false

    @discardableResult
    func draw(_ u: Uniforms, from: MTLTexture? = nil, to: MTLTexture? = nil, into texture: MTLTexture, present: MTLDrawable? = nil, wait: Bool = false) -> Bool {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .dontCare; pass.colorAttachments[0].storeAction = .store
        guard let b = queue.makeCommandBuffer(), let e = b.makeRenderCommandEncoder(descriptor: pass) else { return false }
        var u = u
        e.setRenderPipelineState(pipeline)
        e.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        e.setFragmentTexture(from ?? blank, index: 0); e.setFragmentTexture(to ?? blank, index: 1)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.endEncoding()
        if let present { b.present(present) }
        if measuring { b.addCompletedHandler { [weak self] b in
            let ms = (b.gpuEndTime - b.gpuStartTime) * 1000
            DispatchQueue.main.async { self?.lastCost = ms }
        } }
        b.commit()
        if wait { b.waitUntilCompleted(); lastCost = (b.gpuEndTime - b.gpuStartTime) * 1000 }
        return b.status != .error
    }

    /// One picture, drawn away from the screen.
    func image(_ u: Uniforms, to scene: MTLTexture? = nil, width w: Int, height h: Int) -> CGImage? {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.format, width: w, height: h, mipmapped: false)
        d.usage = [.renderTarget]; d.storageMode = .shared
        guard let t = device.makeTexture(descriptor: d), draw(u, to: scene, into: t, wait: true) else { return nil }
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        t.getBytes(&bytes, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        return CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                         bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?.makeImage()
    }
}
