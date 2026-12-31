import AppKit
import NublooCore
import Metal

/// One wallpaper in the gallery. Photos are downloaded when chosen, and the live sky is drawn by Nubloo.
struct Wall: Identifiable, Equatable {
    enum Group: String, CaseIterable {
        case daily, places, sky, nature, space, abstract, city, pictures
        var title: String { ["Photos of the Day", "Places", "Live Sky", "Nature", "Space", "Abstract", "City", "My Pictures"][Self.allCases.firstIndex(of: self)!] }
    }
    var id: String, name: String, line: String, group: Group, kind: SceneKind
    var time: World.TryTime? = nil, weather: World.TryWeather? = nil
    /// The top of the sky, the horizon and the light, with a number each scene uses its own way (see Shaders).
    var tint: [Uniforms.F] = []
    var picture: String? = nil
    var light: Uniforms.F { tint.last ?? .init(1, 1, 1, 0) }

    func matches(_ words: String) -> Bool {
        let text = "\(name) \(line) \(group.title) \(kind.title)".lowercased()
        return words.lowercased().split(separator: " ").allSatisfy { text.contains($0) }
    }

    static func mine() -> [Wall] {
        Pictures.all().map { Wall(id: "picture:" + $0, name: Pictures.title($0), line: "Your picture", group: .pictures, kind: .picture, picture: $0) }
    }

    private static func c(_ hex: Int, _ w: Float = 0) -> Uniforms.F { .init(Float(hex >> 16 & 255) / 255, Float(hex >> 8 & 255) / 255, Float(hex & 255) / 255, w) }
    private static func sky(_ id: String, _ name: String, _ line: String, _ t: World.TryTime?, _ w: World.TryWeather?) -> Wall {
        Wall(id: id, name: name, line: line, group: .sky, kind: .sky, time: t, weather: w)
    }
    private static func drawn(_ id: String, _ name: String, _ line: String, _ g: Group, _ k: SceneKind, _ a: Uniforms.F, _ b: Uniforms.F, _ l: Uniforms.F) -> Wall {
        Wall(id: id, name: name, line: line, group: g, kind: k, tint: [a, b, l])
    }

    /// The sky that follows the real sun and weather. The other drawn scenes are left out of the gallery, which shows photos.
    static let live = all.filter { $0.group == .sky }
    static let all: [Wall] = [
        sky("live-sky", "Live Sky", "Your real sun, moon and weather", nil, nil),
        Wall(id: "northern-lights", name: "Northern Lights", line: "Takes the colour of your music", group: .sky, kind: .aurora),
        drawn("sunset-sea", "Sunset Sea", "Ocean", .nature, .ocean, c(0x2B2A5E), c(0xF0805A), c(0xFFC46B)),
        drawn("sahara", "Sahara", "Dunes", .nature, .dunes, c(0x3F7FB8), c(0xF3CFA0), c(0xE9A25B)),
        drawn("ringed-giant", "Ringed Giant", "Space", .space, .space, c(0x0B0A1E), c(0x7A3F8C, 0.23), c(0xF2B48A, 1)),
        drawn("blue-summit", "Blue Summit", "A tea hut under a snowy peak", .nature, .summit, c(0x2B2F72), c(0xA58CC0, 1), c(0xF0E2EE)),
        drawn("quiet-lake", "Quiet Lake", "Snowy peak over dark water", .nature, .summit, c(0x2A3439, 0.25), c(0x8F908C), c(0xEDEAE2)),
        drawn("ink-city", "Ink City", "A town in comic ink", .city, .ink, c(0x120608), c(0xD8202C), c(0xFFE9CF)),
        drawn("misty-pines", "Misty Pines", "Forest", .nature, .pines, c(0x4F7F86), c(0xC9DAD3), c(0xFFF0CF)),
        drawn("ultraviolet", "Ultraviolet", "Silk", .abstract, .silk, c(0x1A0B4B), c(0x6B2BE0), c(0xFF6FB5)),
        drawn("blue-hour", "Blue Hour", "Skyline", .city, .town, c(0x14204F, 0.5), c(0x6C79B8), c(0xFFC27A)),
        sky("first-light", "First Light", "Dawn over the hills", .dawn, .clear),
        sky("clear-day", "Clear Day", "Midday sun", .day, .clear),
        sky("golden-hills", "Golden Hills", "Sunset over the hills", .sunset, .clear),
        sky("starry-night", "Starry Night", "The Milky Way and tonight’s moon", .night, .clear),
        sky("rainy-day", "Rainy Day", "Rain over the hills", .day, .rain),
        sky("first-snow", "First Snow", "Snow at dawn", .dawn, .snow),
        sky("morning-fog", "Morning Fog", "Fog in the valleys", .dawn, .fog),
        drawn("moonlit-sea", "Moonlit Sea", "Ocean", .nature, .ocean, c(0x050B22, 1), c(0x24406E), c(0xD6E4FF)),
        drawn("lagoon", "Lagoon", "Ocean", .nature, .ocean, c(0x1C7FC4), c(0xA9E4E6), c(0xFFF3CF)),
        drawn("rose-tide", "Rose Tide", "Ocean", .nature, .ocean, c(0x6A5AA8), c(0xF7B5C4), c(0xFFE3D0)),
        drawn("red-planet", "Red Planet", "Dunes", .nature, .dunes, c(0x4A1F1C), c(0xC7704A, 0.35), c(0xD9693A)),
        drawn("white-sands", "White Sands", "Dunes under the moon", .nature, .dunes, c(0x0C1536, 0.9), c(0x5D74A8, 0.30), c(0xBFD0F2)),
        drawn("dawn-summit", "Dawn Summit", "Snowy peak over a lake", .nature, .summit, c(0x4A4A86), c(0xF3A58C), c(0xFFE7D2)),
        drawn("ink-midnight", "Ink Midnight", "A town in comic ink", .city, .ink, c(0x07090F), c(0x3B4CC0), c(0xFFE27A)),
        drawn("evening-firs", "Evening Firs", "Forest", .nature, .pines, c(0x3B2B63), c(0xF29A78), c(0xFFD39A)),
        drawn("winter-wood", "Winter Wood", "Forest in the snow", .nature, .pines, c(0x5E7896), c(0xDCE6F0, 0.8), c(0xFFFFFF)),
        drawn("night-forest", "Night Forest", "Forest", .nature, .pines, c(0x07182B, 1), c(0x2B5A6B), c(0xDDEBFF)),
        drawn("deep-field", "Deep Field", "Space", .space, .space, c(0x070A1C), c(0x2458B8), c(0xFF7FA0)),
        drawn("ember-nebula", "Ember Nebula", "Space", .space, .space, c(0x12060A), c(0xB8371F), c(0xFFB85C)),
        drawn("blue-world", "Blue World", "Space", .space, .space, c(0x050914), c(0x1B5FA8, 0.31), c(0xA8E2FF)),
        drawn("emerald-cloud", "Emerald Cloud", "Space", .space, .space, c(0x04120F), c(0x0F8F74), c(0xB4F27A)),
        drawn("lava", "Lava", "Silk", .abstract, .silk, c(0x3A0713), c(0xE8402A), c(0xFFC04D)),
        drawn("deep-water", "Deep Water", "Silk", .abstract, .silk, c(0x04243F), c(0x0E7FB0), c(0x7FF0DE)),
        drawn("graphite", "Graphite", "Silk", .abstract, .silk, c(0x0E0F12, 0.0), c(0x3A3D45, 0.3), c(0xA9AEBB)),
        drawn("peach", "Peach", "Silk", .abstract, .silk, c(0xE58A7B), c(0xFFC2A1), c(0xFFF0D9)),
        drawn("moss", "Moss", "Silk", .abstract, .silk, c(0x0E2A1E), c(0x3F8A56, 0.3), c(0xD9EB8F)),
        drawn("neon-harbour", "Neon Harbour", "Skyline", .city, .town, c(0x12082E, 0.3), c(0x9A2F8E), c(0x5CE6FF)),
        drawn("late-sun", "Late Sun", "Skyline", .city, .town, c(0x3C3F78), c(0xF59A6A), c(0xFFD98A)),
    ]

    /// Colours any drawn wallpaper can wear: the top of the sky, the horizon and the light.
    static let palettes: [[Uniforms.F]] = [
        [c(0x2B2A5E), c(0xF0805A), c(0xFFC46B)], [c(0x6A5AA8), c(0xF7B5C4), c(0xFFE3D0)], [c(0x4A1F1C), c(0xC7704A), c(0xF08A50)], [c(0x3A0713), c(0xE8402A), c(0xFFC04D)],
        [c(0xC98A3A), c(0xF6D79A), c(0xFFF3CF)], [c(0x0E2A1E), c(0x3F8A56), c(0xD9EB8F)], [c(0x04243F), c(0x0E7FB0), c(0x7FF0DE)], [c(0x1C7FC4), c(0xA9E4E6), c(0xFFF3CF)],
        [c(0x050B22), c(0x24406E), c(0xD6E4FF)], [c(0x1A0B4B), c(0x6B2BE0), c(0xFF6FB5)], [c(0x12082E), c(0x9A2F8E), c(0x5CE6FF)], [c(0x15161A), c(0x4A4D56), c(0xE2E5EC)],
    ]

    /// What the shaders need to draw it away from the desktop.
    @MainActor func uniforms(_ world: World, width: Double, height: Double, clock: Double) -> Uniforms {
        var u = Uniforms(); u.res = .init(Float(width), Float(height), Float(clock), Float(height / 900)); u.scene = .init(0, Float(kind.rawValue), 1, 0)
        world.moment(time, weather).fill(&u, aspect: width / height); u.extra.y = 3.7; u.setTint(from: [], to: tint)
        return u
    }
}

/// Small still pictures of the wallpapers, drawn one at a time away from the main thread.
@MainActor
final class Thumbs: ObservableObject {
    @Published private(set) var images: [String: CGImage] = [:]
    private let world: World, renderer: Renderer
    private var asked = Set<String>(), last: Task<Void, Never>?
    init(world: World, renderer: Renderer) { self.world = world; self.renderer = renderer }

    func want(_ w: Wall) {
        guard asked.insert(w.id).inserted else { return }
        if let p = w.picture, Photos.id(p) != nil {
            Task { if let i = await Photos.small(p) { images[w.id] = i } else { asked.remove(w.id) } }
            return
        }
        let u = w.uniforms(world, width: 640, height: 360, clock: 47), r = renderer, before = last
        last = Task {
            await before?.value
            images[w.id] = await Task.detached(priority: .userInitiated) { () -> CGImage? in
                if let p = w.picture { return Pictures.small(p) }
                return r.image(u, width: 640, height: 360)
            }.value
        }
    }
    /// The live sky changes through the day, so its picture is made again each time the window opens.
    func renew() { asked.remove("live-sky") }
    func forget(_ id: String) { asked.remove(id); images[id] = nil }
}
