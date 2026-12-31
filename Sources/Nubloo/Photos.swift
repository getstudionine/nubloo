import NublooCore
import SwiftUI

/// Real photos for the desktop, up to 3840 pixels wide: Bing's pictures of the day, as in TwoDots, and a set of places whose
/// photographers gave them away for any use. None come with the app: one is downloaded when it is chosen.
@MainActor
final class Photos: ObservableObject {
    /// Newest first. Older days stay in the list, so it grows.
    @Published private(set) var daily: [Bing.Photo] = []
    @Published private(set) var problem: String?
    private var asked = Date.distantPast, busy = false
    init() { if let d = UserDefaults.standard.data(forKey: "daily"), let l = try? JSONDecoder().decode([Bing.Photo].self, from: d) { daily = l.filter { Bing.safe($0.id) } } }

    var walls: [Wall] {
        daily.map { Wall(id: "picture:" + Self.file($0.id), name: $0.title, line: $0.place + ($0.by.isEmpty ? "" : ". \($0.by), from Bing"), group: .daily, kind: .picture, picture: Self.file($0.id)) }
            + Self.places.map { Wall(id: "picture:" + Self.file($0.id), name: $0.name, line: "\($0.line). Photo: \($0.by), Wikimedia Commons", group: .places, kind: .picture, picture: Self.file($0.id)) }
    }

    /// Asks for the newest photos, at most once an hour.
    func load(keeping liked: Set<String>) {
        guard !busy, Date().timeIntervalSince(asked) > 3600 else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                var new: [Bing.Photo] = []
                for n in 0...1 { for p in Bing.photos(try await Self.get(Bing.page(n), limit: 1 << 20)) ?? [] where !new.contains(where: { $0.id == p.id }) { new.append(p) } }
                guard !new.isEmpty else { problem = "Bing's photos could not be read."; return }
                let old = daily.filter { o in !new.contains { $0.id == o.id } }
                daily = new + old.enumerated().filter { $0.offset < 45 || liked.contains("picture:" + Self.file($0.element.id)) }.map(\.element)
                asked = Date(); problem = nil
                if let d = try? JSONEncoder().encode(daily) { UserDefaults.standard.set(d, forKey: "daily") }
            } catch { problem = "The newest photos could not be reached. Check your connection." }
        }
    }

    // MARK: Files

    nonisolated static func file(_ id: String) -> String { "Photos/\(id).jpg" }
    /// The photo a file name stands for, or nil for one of the user's own pictures.
    nonisolated static func id(_ file: String) -> String? { file.hasPrefix("Photos/") && file.hasSuffix(".jpg") ? String(file.dropFirst(7).dropLast(4)) : nil }
    nonisolated static func address(_ file: String, small: Bool) -> URL? {
        guard let id = id(file) else { return nil }
        if let p = places.first(where: { $0.id == id }) {
            let name = p.path.split(separator: "/").last!
            return URL(string: "https://upload.wikimedia.org/wikipedia/commons/thumb/\(p.path)/\(small ? 960 : 3840)px-\(name)")
        }
        return small ? Bing.small(id) : Bing.full(id)
    }

    nonisolated static func get(_ url: URL, limit: Int) async throws -> Data {
        var r = URLRequest(url: url, timeoutInterval: 60); r.setValue("Nubloo", forHTTPHeaderField: "User-Agent")
        let (d, answer) = try await URLSession.shared.data(for: r)
        guard (answer as? HTTPURLResponse)?.statusCode == 200, d.count <= limit else { throw URLError(.badServerResponse) }
        return d
    }

    /// Downloads a chosen photo if it is not on this Mac yet. The newest eight stay, and `keep` always does.
    nonisolated static func fetch(_ file: String, keep: Set<String>) async throws {
        guard let from = address(file, small: false) else { return }
        let fm = FileManager.default, to = Pictures.folder.appendingPathComponent(file), dir = to.deletingLastPathComponent()
        guard !fm.fileExists(atPath: to.path) else { return }
        let d = try await get(from, limit: Bing.largest)
        guard d.starts(with: [0xFF, 0xD8, 0xFF]) else { throw URLError(.cannotDecodeContentData) }
        try fm.createDirectory(at: dir, withIntermediateDirectories: true); try d.write(to: to, options: .atomic)
        let made = { (u: URL) in (try? u.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast }
        let all = ((try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.creationDateKey])) ?? []).filter { $0.pathExtension == "jpg" }.sorted { made($0) > made($1) }
        for u in all.dropFirst(8) where !keep.contains("Photos/" + u.lastPathComponent) && u.lastPathComponent != to.lastPathComponent { try? fm.removeItem(at: u) }
    }

    /// The small photo for the list, kept in Caches.
    nonisolated static func small(_ file: String) async -> CGImage? {
        guard let from = address(file, small: true), let id = id(file) else { return nil }
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("com.studionine.nubloo/Photos"), at = dir.appendingPathComponent(id + ".jpg")
        if !FileManager.default.fileExists(atPath: at.path) {
            guard let d = try? await get(from, limit: 4 << 20) else { return nil }
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true); try? d.write(to: at, options: .atomic)
        }
        return Pictures.small(at: at)
    }

    // MARK: Places

    struct Place { var id: String, name: String, line: String, by: String, path: String }
    /// Photos on Wikimedia Commons that are CC0 or in the public domain.
    nonisolated static let places = [
        Place(id: "fuji-sunset", name: "Fuji at Sunset", line: "Mount Fuji, Japan", by: "Romain Guy", path: "6/66/Mount_Fuji_at_sunset%2C_March_2025.jpg"),
        Place(id: "denali-night", name: "Quiet Lake", line: "Denali over Wonder Lake, Alaska", by: "Mary Lewandowski", path: "5/5a/Denali%2C_seen_from_Wonder_Lake%2C_around_2-30_am._%282701cb23-1071-4701-a4b6-09ffe990e291%29.jpg"),
        Place(id: "denali-dawn", name: "Alpenglow", line: "First light on Denali, Alaska", by: "Mary Lewandowski", path: "1/10/Sunrise_tinging_the_top_of_Denali_pink_with_alpenglow_around_4_am%2C_as_seen_from_north_of_Wonder_Lake._%28e885fa3a-6679-4523-858e-9af1ae55d4b5%29.jpg"),
        Place(id: "paris-blue", name: "Paris Blue Hour", line: "Pont de Bir-Hakeim, Paris", by: "Pierre Blaché", path: "3/31/Pont_de_Bir-Hakeim_at_night%2C_Paris_3_February_2019.jpg"),
        Place(id: "paris-gold", name: "Paris Gold", line: "Bir-Hakeim bridge, Paris", by: "Pierre Blaché", path: "1/1d/Bir-Hakeim_bridge%2C_Paris_24_June_2021.jpg"),
        Place(id: "vitoria", name: "Harbour Lights", line: "Vitória, Brazil", by: "Vitor Jubini", path: "4/46/VitorJubini_TerceiraPonte_Vitoria_ES_%2827121005458%29.jpg"),
        Place(id: "city-night", name: "Moscow Lights", line: "The Kremlin and the river, Moscow", by: "Arkady Lifshits", path: "f/f7/City_night_lights._%28Unsplash%29.jpg"),
        Place(id: "expo-bridge", name: "Two Arches", line: "Expo Bridge, Daejeon, Korea", by: "Kokoloris", path: "c/c1/Expo_Bridge_Daejeon_at_night.jpg"),
        Place(id: "trestle", name: "High Trestle", line: "High Trestle Trail Bridge, Iowa", by: "Tony Webster", path: "c/c0/High_Trestle_Trail_Bridge%2C_Madrid%2C_Iowa%2C_United_States_%28Unsplash_F9o7u-CnDJk%29.jpg"),
        Place(id: "mount-cook", name: "Frozen Lake", line: "Hooker Lake and Mount Cook, New Zealand", by: "Pseudopanax", path: "2/26/Frozen_Hooker_Glacier_Lake_with_Hooker_Glacier_terminus_and_Mount_Cook_in_the_background.jpg"),
        Place(id: "fog-lake", name: "Rolling Fog", line: "Snowy cliffs over a still lake", by: "Kimon Maritz", path: "1/1b/The_fog_was_rolling_in_%28Unsplash%29.jpg"),
        Place(id: "lake-gunn", name: "Winter Morning", line: "Lake Gunn, New Zealand", by: "Pseudopanax", path: "5/59/Disappearing_Peaks_reflecting_in_Lake_Gunn_on_a_calm_winter_morning.jpg"),
        Place(id: "snow-pond", name: "Snow Pond", line: "Ice at the foot of the mountains", by: "Johannes Groll", path: "6/60/Bottom_of_mountain_snow_pond_%28Unsplash%29.jpg"),
        Place(id: "frost-web", name: "Frozen Web", line: "Frost on a spider’s web", by: "Nicolas Picard", path: "5/5e/A_frozen_kingdom_%28Unsplash%29.jpg"),
        Place(id: "fuji-far", name: "Fuji from Afar", line: "Mount Fuji from Mount Tonmaku, Japan", by: "Alpsdake", path: "e/ef/Mount_Fuji_from_Mount_Tonmaku_%282026-01-31%29.jpg"),
    ]
}

/// The sky of a photo, in a widget's own points: what is left of a clock that stands behind the mountains or the town.
struct Horizon: Shape {
    let stage: Stage, at: CGPoint, sky: Skyline
    func path(in r: CGRect) -> Path {
        let w = stage.size.width, h = stage.size.height, aspect = w / h
        let line = stride(from: r.minX, through: r.maxX, by: 2).map { x in CGPoint(x: x, y: sky.height((stage.origin.x + at.x + x) / w, aspect: aspect) * h - stage.origin.y - at.y) }
        // The hour must stay readable: where too much of the digits would be hidden, the clock stands in front.
        let digits = line.filter { abs($0.x - r.midX) < r.width * 0.28 }
        guard digits.filter({ $0.y < r.minY + r.height * 0.50 }).count < digits.count / 6 else { return Path(r) }
        var p = Path(); p.move(to: CGPoint(x: r.minX, y: r.minY - 40)); for q in line { p.addLine(to: CGPoint(x: q.x, y: max(q.y, r.minY - 40))) }
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY - 40)); p.closeSubpath(); return p
    }
}
