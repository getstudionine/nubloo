import AppKit
import DriftCore
import Metal

/// Everything the wallpaper and the widgets share: the scene, the sky now, the weather and the music.
@MainActor
final class World: ObservableObject {
    /// A time or weather to look at instead of the real one, from the menu.
    enum TryTime: String, CaseIterable {
        case dawn, day, sunset, night
        var sun: SunPosition {
            switch self {
            case .dawn: return .init(elevation: 1, hourAngle: -92)
            case .day: return .init(elevation: 46, hourAngle: 12)
            case .sunset: return .init(elevation: 0, hourAngle: 92)
            case .night: return .init(elevation: -40, hourAngle: 165)
            }
        }
    }
    enum TryWeather: String, CaseIterable {
        case clear, cloudy, rain, snow, fog
        var weather: (cloud: Double, rain: Double, snow: Double, fog: Double) {
            switch self {
            case .clear: return (0.12, 0, 0, 0)
            case .cloudy: return (0.85, 0, 0, 0)
            case .rain: return (0.95, 0.75, 0, 0)
            case .snow: return (0.9, 0, 0.8, 0)
            case .fog: return (0.6, 0, 0, 1)
            }
        }
    }

    private let store = UserDefaults.standard
    @Published private(set) var scene = SceneKind.sky
    /// The picture that is shown, when the scene is one.
    private(set) var picture: String?, texture: MTLTexture?, pictureColour: RGB?
    /// The colour of the wallpaper, for widgets that match it: light enough to stand out on glass.
    var sceneColour: RGB {
        switch scene {
        case .aurora: return [0.42, 0.95, 0.70]
        case .picture: let c = pictureColour ?? [1, 0.8, 0.5]; return c + (RGB(1, 1, 1) - c) * 0.22
        case .sky:
            let c = moment.colours, warm = RGB(1.0, 0.80, 0.42), cool = RGB(0.74, 0.82, 1.0)
            return warm + (cool - warm) * c.night
        }
    }
    func night(at date: Date) -> Bool { (fixed != nil && date == fixed ? moment.sun : sun(at: date)).elevation < -0.8 }
    private var wanted = 0
    /// When the sun comes up and goes down that day, where the Mac is.
    func sunTimes(on day: Date) -> (rise: Date?, set: Date?) {
        guard let place else { return (nil, nil) }
        let start = Calendar.current.startOfDay(for: day)
        return SunTimes.between(start, start.addingTimeInterval(86400), latitude: place.latitude, longitude: place.longitude)
    }
    func command(_ c: String) { stream.send(c) }
    @Published var tryTime: TryTime? { didSet { if fixed == nil { store.set(tryTime?.rawValue, forKey: "tryTime") } } }
    @Published var tryWeather: TryWeather? { didSet { store.set(tryWeather?.rawValue, forKey: "tryWeather") } }
    @Published private(set) var weather: Weather?
    @Published private(set) var track: NowPlayingStream.Item?
    @Published private(set) var cover: NSImage?
    @Published private(set) var coverColour = RGB(0.30, 0.90, 0.62)
    private(set) var place: Place?
    let stream = NowPlayingStream()
    private var weatherTimer: Timer?
    private var fetched = Date.distantPast

    private let renderer: Renderer

    init(renderer: Renderer) {
        self.renderer = renderer
        if store.string(forKey: "scene") == "aurora" { scene = .aurora }
        tryTime = store.string(forKey: "tryTime").flatMap(TryTime.init)
        tryWeather = store.string(forKey: "tryWeather").flatMap(TryWeather.init)
        let table = (try? String(contentsOfFile: "/usr/share/zoneinfo/zone.tab", encoding: .utf8)) ?? ""
        place = Place(zone: TimeZone.current.identifier, table: table)
    }

    func show(_ kind: SceneKind) {
        wanted += 1; picture = nil; texture = nil; scene = kind
        store.set(kind == .aurora ? "aurora" : "sky", forKey: "scene")
    }

    /// Reads the picture first, away from the main thread, and then changes to it. One that can't be read changes nothing.
    func show(picture file: String) {
        wanted += 1; let mine = wanted, r = renderer
        Task {
            let (t, c) = await Task.detached(priority: .userInitiated) { (Pictures.texture(file, r), Pictures.colour(file)) }.value
            guard mine == wanted else { return }
            guard let t else { NSSound.beep(); return }
            picture = file; texture = t; pictureColour = c; scene = .picture
            store.set("picture:" + file, forKey: "scene")
        }
    }

    /// The time the widgets show. Fixed only in the pictures of a setup.
    private(set) var fixed: Date?
    func now(_ date: Date = Date()) -> Date { fixed ?? date }

    /// Made-up weather and music, so a picture for others never shows whose Mac it was taken on.
    func sample(_ s: Setup) {
        // A spring day, and the same weather and song as Cooper's own sample data, so the dock agrees with the widgets.
        fixed = Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 20, hour: s.hour, minute: 41))
        place = Place(name: "Lisbon", latitude: 38.7, longitude: Double(TimeZone.current.secondsFromGMT(for: fixed!)) / 240)
        weather = Weather(temperature: 21, feelsLike: 21, high: 24, low: 15, code: 1, cloud: 0.3, wind: 9)
        let base = Calendar.current.dateInterval(of: .hour, for: fixed!)!.start, day = Calendar.current.startOfDay(for: fixed!)
        weather!.hours = (0..<12).map { .init(date: base.addingTimeInterval(Double($0) * 3600), temperature: 19 + 4.5 * cos(Double($0) * 0.55), code: [1, 1, 2, 2, 3, 61, 61, 3, 2, 1, 0, 0][$0]) }
        weather!.days = zip([24, 22, 19, 21, 25, 26], zip([15, 14, 12, 11, 14, 16], [1, 2, 61, 3, 0, 0])).enumerated().map {
            .init(date: day.addingTimeInterval(Double($0) * 86400), high: Double($1.0), low: Double($1.1.0), code: $1.1.1) }
        track = .init(title: "Slow Orbit", artist: "The Night Shift", duration: 214, elapsed: 60, at: Date(), rate: 1, playing: true, bundle: "", name: "Music", artHash: 0)
        cover = NSImage(size: CGSize(width: 120, height: 120), flipped: false) { r in
            NSGradient(colors: s.cover.map { NSColor(red: CGFloat($0.x), green: CGFloat($0.y), blue: CGFloat($0.z), alpha: 1) })!.draw(in: r, angle: 60)
            NSColor.white.withAlphaComponent(0.85).setFill(); NSBezierPath(ovalIn: CGRect(x: 38, y: 34, width: 44, height: 44)).fill()
            return true
        }
        scene = s.scene; tryTime = s.time; picture = nil; texture = nil
        if let p = s.picture { texture = Pictures.texture(p, renderer); pictureColour = Pictures.colour(p); picture = p; scene = .picture }
    }

    func start() {
        if let s = store.string(forKey: "scene"), s.hasPrefix("picture:") { show(picture: String(s.dropFirst(8))) }
        stream.onChange = { [weak self] in self?.musicChanged() }
        stream.start()
        refreshWeather()
        // Asked for every 20 minutes; checked more often so that a Mac that slept or was offline catches up soon.
        weatherTimer = Timer.scheduledTimer(withTimeInterval: 120, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshWeather() }
        }
        weatherTimer?.tolerance = 30
    }

    func refreshWeather() {
        guard let place, Date().timeIntervalSince(fetched) > 20 * 60 else { return }
        Task {
            var request = URLRequest(url: Weather.url(place)); request.timeoutInterval = 15
            guard let (data, reply) = try? await URLSession.shared.data(for: request),
                  (reply as? HTTPURLResponse)?.statusCode == 200, let w = Weather(json: data) else { return }
            weather = w; fetched = Date()
        }
    }

    func sun(at date: Date) -> SunPosition {
        // Without a known place: the middle of the time zone, at a middling latitude.
        SunPosition(date: date, latitude: place?.latitude ?? 40,
                    longitude: place?.longitude ?? Double(TimeZone.current.secondsFromGMT(for: date)) / 240)
    }

    var moment: Moment {
        let now = Date()
        var m = Moment(sun: tryTime?.sun ?? sun(at: now), moonPhase: Moon.phase(now), southern: (place?.latitude ?? 40) < 0)
        if let w = weather { m.cloud = w.cloud; m.rain = w.rain; m.snow = w.snow; m.fog = w.fog; m.wind = w.wind }
        if let t = tryWeather?.weather { m.cloud = t.cloud; m.rain = t.rain; m.snow = t.snow; m.fog = t.fog }
        return m
    }

    private func musicChanged() {
        track = stream.current
        cover = stream.art.flatMap { NSImage(data: $0.data) }
        if let c = cover.flatMap(Self.colour) { coverColour = c }
    }

    /// The strongest colour of a cover: its pixels averaged, the vivid ones counting most, then made bright.
    nonisolated static func colour(_ image: NSImage) -> RGB? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        var px = [UInt8](repeating: 0, count: 24 * 24 * 4)
        guard let ctx = CGContext(data: &px, width: 24, height: 24, bitsPerComponent: 8, bytesPerRow: 96, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 24, height: 24))
        var sum = RGB(0, 0, 0), weight: Float = 0
        for i in stride(from: 0, to: px.count, by: 4) {
            let c = RGB(Float(px[i]), Float(px[i + 1]), Float(px[i + 2])) / 255
            let vivid = c.max() - c.min(), w = vivid * vivid + 0.002
            sum += c * w; weight += w
        }
        let c = sum / weight
        guard c.max() > 0.02 else { return nil }
        let bright = c / c.max(), pure = bright - bright.min() * 0.75
        return bright.max() - bright.min() < 0.08 ? bright : pure / pure.max()
    }
}
