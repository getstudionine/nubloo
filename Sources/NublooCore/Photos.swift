import Foundation

/// Bing's pictures of the day, the same source TwoDots uses. Only these addresses are built, from names that are checked first.
public enum Bing {
    public struct Photo: Codable, Equatable {
        public var id: String, title: String, place: String, by: String
    }
    /// The largest photo taken.
    public static let largest = 64 << 20

    /// Letters, digits and a few marks: all that is allowed inside an address or a file name.
    public static func safe(_ id: String) -> Bool {
        id.hasPrefix("OHR.") && id.count <= 120 && id.allSatisfy { ($0.isASCII && ($0.isLetter || $0.isNumber)) || "._-".contains($0) }
    }
    public static func page(_ n: Int) -> URL { URL(string: "https://www.bing.com/HPImageArchive.aspx?format=js&idx=\(min(max(n, 0), 1) * 8)&n=8&mkt=en-US")! }
    /// The photo at 3840 by 2160, or a small one for the list.
    public static func full(_ id: String) -> URL? { safe(id) ? URL(string: "https://www.bing.com/th?id=\(id)_UHD.jpg") : nil }
    public static func small(_ id: String) -> URL? { safe(id) ? URL(string: "https://www.bing.com/th?id=\(id)_640x360.jpg") : nil }

    /// The photos in Bing's answer, or nil when it can't be read. Ones Bing does not offer as a wallpaper are left out.
    public static func photos(_ data: Data) -> [Photo]? {
        guard let top = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let images = top["images"] as? [[String: Any]] else { return nil }
        return images.compactMap { i in
            guard i["wp"] as? Bool != false, let base = i["urlbase"] as? String, base.hasPrefix("/th?id="), case let id = String(base.dropFirst(7)), safe(id) else { return nil }
            let parts = (i["copyright"] as? String ?? "").components(separatedBy: " (©"), title = i["title"] as? String ?? ""
            let by = parts.count > 1 ? "©" + parts[1].trimmingCharacters(in: CharacterSet(charactersIn: ")")) : ""
            return Photo(id: id, title: title.isEmpty || title == "Info" ? parts[0] : title, place: parts[0], by: by)
        }
    }
}

/// Where the sky ends in a photo, so that a clock can stand behind what rises into it.
public struct Skyline: Equatable, Sendable {
    /// How far down the sky reaches in each column, as parts of the photo's height.
    public var line: [Double]
    /// The photo's width over its height.
    public var wide: Double

    /// From small RGBA pixels. Nil when there is no clear sky, as in a forest, a room or a stormy sky.
    public init?(pixels p: [UInt8], width w: Int, height h: Int) {
        guard w > 8, h > 8, p.count >= w * h * 4 else { return nil }
        let c = (0..<w * h).map { SIMD3<Double>(Double(p[$0 * 4]), Double(p[$0 * 4 + 1]), Double(p[$0 * 4 + 2])) }
        // How strongly the picture changes at each point, over three pixels each way so that grain counts for little.
        var edge = [Double](repeating: 0, count: w * h)
        for y in 1..<(h - 1) { for x in 1..<(w - 1) {
            let i = y * w + x
            let down = c[i + w - 1] + 2 * c[i + w] + c[i + w + 1] - c[i - w - 1] - 2 * c[i - w] - c[i - w + 1]
            let across = c[i + 1 - w] + 2 * c[i + 1] + c[i + 1 + w] - c[i - 1 - w] - 2 * c[i - 1] - c[i - 1 + w]
            edge[i] = ((down * down).sum() + (across * across).sum()).squareRoot() / 4
        } }
        // One line from side to side that follows edges, with as few edges as possible above it: a sky is calm, land is not.
        let strong = max(14, edge.sorted()[edge.count * 85 / 100]), faint = max(0.16, 7 / strong)
        var cost = [Double](repeating: 0, count: w * h), above = [Double](repeating: 0, count: w * h)
        for x in 0..<w { var sum = 0.0; for y in 0..<h {
            let e = edge[y * w + min(max(x, 1), w - 2)] / strong
            above[y * w + x] = sum; cost[y * w + x] = (y < 2 || y > h - 3 ? 3 : 0) - 1.6 * min(e, 1.2) + 0.55 * min(sum, 12)
            sum += min(max(0, e - faint), 1)   // the slow change of colour in a clear sky does not count
        } }
        let reach = max(3, h / 26)
        var back = [Int](repeating: 0, count: w * h)
        for x in 1..<w { for y in 0..<h {
            var best = Double.infinity, from = y
            for q in max(0, y - reach)...min(h - 1, y + reach) { let v = cost[q * w + x - 1] + 0.10 * Double(abs(q - y)); if v < best { best = v; from = q } }
            cost[y * w + x] += best; back[y * w + x] = from
        } }
        var path = [Int](repeating: 0, count: w); path[w - 1] = (0..<h).min { cost[$0 * w + w - 1] < cost[$1 * w + w - 1] }!
        for x in stride(from: w - 1, to: 0, by: -1) { path[x - 1] = back[path[x] * w + x] }
        // Only a calm sky with a clear end counts.
        let busy = (0..<w).map { above[max(0, path[$0] - 2) * w + $0] }.sorted(), firm = (0..<w).filter { x in (-2...2).contains { d in edge[min(max(path[x] + d, 0), h - 1) * w + min(max(x, 1), w - 2)] > strong * 0.30 } }.count
        let smooth = path.map { Double($0) / Double(h) }, sorted = smooth.sorted()
        guard busy[w / 2] < 1.5, busy[w * 85 / 100] < 5, firm > w * 7 / 10, sorted[w / 2] > 0.15, sorted[w / 2] < 0.92 else { return nil }
        line = smooth; wide = Double(w) / Double(h)
    }

    /// The end of the sky on a screen, both as parts of the screen. The same fit as `picture` in Shaders, for a photo that holds still.
    public func height(_ x: Double, aspect: Double) -> Double {
        var u = wide > aspect ? (x - 0.62) * aspect / wide + 0.62 : x
        u = (u - 0.5) * 0.965 + 0.5
        let f = min(max(u, 0), 1) * Double(line.count - 1), i = Int(f), j = min(i + 1, line.count - 1)
        let v = ((line[i] + (line[j] - line[i]) * (f - Double(i))) - 0.5) / 0.965 + 0.5
        return wide > aspect ? v : (v - 0.5) * aspect / wide + 0.5
    }
}
