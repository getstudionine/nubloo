import AppKit
import NublooCore
import ImageIO
import Metal
import UniformTypeIdentifiers

/// The user's own pictures, kept in Application Support. They stay on this Mac: none come with the app.
enum Pictures {
    static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Nubloo/Pictures")

    static func all() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
            .filter { UTType(filenameExtension: ($0 as NSString).pathExtension)?.conforms(to: .image) == true }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// "04_EVENT_HORIZON.jpg" reads "Event Horizon".
    static func title(_ file: String) -> String {
        let words = (file as NSString).deletingPathExtension.replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: #"^\d{1,2} +(?=\S)"#, with: "", options: .regularExpression)
        return words == words.uppercased() ? words.capitalized : words
    }

    /// Copies a picture in, under a new name if that one is taken, and returns the name.
    static func add(_ url: URL) throws -> String {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let base = url.deletingPathExtension().lastPathComponent; var name = url.lastPathComponent, n = 2
        while FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).path) {
            name = "\(base) \(n).\(url.pathExtension)"; n += 1
        }
        try FileManager.default.copyItem(at: url, to: folder.appendingPathComponent(name))
        return name
    }

    static func small(_ file: String) -> CGImage? { small(at: folder.appendingPathComponent(file)) }
    static func small(at url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 720,
                                                               kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary)
    }

    /// Where its sky ends, if it has a clear one.
    static func skyline(_ file: String) -> Skyline? {
        guard let source = CGImageSourceCreateWithURL(folder.appendingPathComponent(file) as CFURL, nil),
              let i = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 480,
                                                                      kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { return nil }
        var bytes = [UInt8](repeating: 0, count: i.width * i.height * 4)
        let drawn = bytes.withUnsafeMutableBytes { b in
            guard let c = CGContext(data: b.baseAddress, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: i.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height)); return true
        }
        return drawn ? Skyline(pixels: bytes, width: i.width, height: i.height) : nil
    }

    /// The colour widgets take from a picture.
    static func colour(_ file: String) -> RGB? {
        guard let source = CGImageSourceCreateWithURL(folder.appendingPathComponent(file) as CFURL, nil),
              let small = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 96] as CFDictionary) else { return nil }
        return World.colour(NSImage(cgImage: small, size: .zero))
    }

    /// Reads a picture at screen size, with smaller copies of itself that the widgets' glass uses as its blur.
    static func texture(_ file: String, _ r: Renderer) -> MTLTexture? {
        guard let source = CGImageSourceCreateWithURL(folder.appendingPathComponent(file) as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 3840,
                kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary),
              let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: image.width, height: image.height, mipmapped: true)
        guard let t = r.device.makeTexture(descriptor: d), let data = ctx.data,
              let b = r.queue.makeCommandBuffer(), let blit = b.makeBlitCommandEncoder() else { return nil }
        t.replace(region: MTLRegionMake2D(0, 0, image.width, image.height), mipmapLevel: 0, withBytes: data, bytesPerRow: image.width * 4)
        blit.generateMipmaps(for: t); blit.endEncoding(); b.commit(); b.waitUntilCompleted()
        return t
    }
}
