import AppKit
import NublooCore
import SwiftUI

enum WidgetSize: CaseIterable {
    case small, strip, medium, large, wide
    var points: CGSize {
        switch self {
        case .small: return CGSize(width: 164, height: 164)
        case .strip: return CGSize(width: 344, height: 74)
        case .medium: return CGSize(width: 344, height: 164)
        case .large: return CGSize(width: 344, height: 344)
        case .wide: return CGSize(width: 860, height: 430)
        }
    }
}

enum WidgetGroup: String, CaseIterable {
    case time, calendar, personal, weather, music, battery, system
    var title: String { rawValue.capitalized }
}

/// Every widget there is. The raw value is saved, so it never changes.
enum Design: String, Codable, CaseIterable {
    case flip, dial, led, neon, stack, hourglass, dayArc, words, tall, frost
    case date, monthLeft, month, week, year, upNext, planner
    case reminders, note, photo, photoWide
    case sky, weatherNow, hours, days, moon, sunrise
    case vinyl, cassette, cover, player, sleeve, playing
    case charge, cell
    case revs, memory, gauges, stick, drive, processor, network

    var group: WidgetGroup {
        switch self {
        case .flip, .dial, .led, .neon, .stack, .hourglass, .dayArc, .words, .tall, .frost: return .time
        case .date, .monthLeft, .month, .week, .year, .upNext, .planner: return .calendar
        case .reminders, .note, .photo, .photoWide: return .personal
        case .sky, .weatherNow, .hours, .days, .moon, .sunrise: return .weather
        case .vinyl, .cassette, .cover, .player, .sleeve, .playing: return .music
        case .charge, .cell: return .battery
        case .revs, .memory, .gauges, .stick, .drive, .processor, .network: return .system
        }
    }
    var title: String {
        switch self {
        case .flip: return "Flip Clock"
        case .led: return "LED Sign"
        case .monthLeft: return "Days Left"
        case .sky: return "Sky"
        case .cover: return "Cover"
        case .revs: return "Rev Counter"
        case .memory: return "Memory Glass"
        case .stick: return "Memory Stick"
        case .drive: return "Hard Disk"
        case .dayArc: return "Day Arc"
        case .dial: return "Watch"
        case .stack: return "Rollers"
        case .neon: return "Neon Sign"
        case .hourglass: return "Hourglass"
        case .cassette: return "Cassette"
        case .words: return "In Words"
        case .date: return "Tear-off"
        case .month: return "Month"
        case .week: return "Week"
        case .year: return "Year in Dots"
        case .upNext: return "Up Next"
        case .weatherNow: return "Thermometer"
        case .hours: return "Hours"
        case .days: return "Days"
        case .moon: return "Moon"
        case .player: return "Player"
        case .sleeve: return "Sleeve"
        case .vinyl: return "Turntable"
        case .playing: return "Playing"
        case .charge: return "Battery"
        case .cell: return "Battery Strip"
        case .gauges: return "Dashboard"
        case .processor: return "Level Meter"
        case .network: return "Network"
        case .tall: return "Tall Clock"
        case .frost: return "Frosted Clock"
        case .planner: return "Day Planner"
        case .reminders: return "Reminders"
        case .note: return "Note"
        case .photo: return "Photo"
        case .photoWide: return "Wide Photo"
        case .sunrise: return "Sunrise"
        }
    }
    var size: WidgetSize {
        switch self {
        case .dial, .stack, .hourglass, .date, .month, .weatherNow, .moon, .player, .sleeve, .charge, .revs, .memory, .photo, .sunrise: return .small
        case .week, .playing, .cell: return .strip
        case .flip, .led, .neon, .cassette, .monthLeft, .sky, .cover, .stick, .drive, .network, .dayArc, .words, .year, .upNext, .hours, .days, .vinyl, .gauges, .processor, .note, .photoWide: return .medium
        case .planner, .reminders: return .large
        case .tall, .frost: return .wide
        }
    }
    var corner: CGFloat { self == .dial ? 82 : 26 }
    /// Holds something of the user's own, so it is only ever added by hand.
    var isPersonal: Bool { group == .personal || self == .upNext || self == .planner }
    var needsStats: Bool { group == .system || group == .battery }
}

/// What a widget is made of: glass, nothing at all, or one of Cooper's palettes. Any mix works with any design.
enum WidgetStyle: String, Codable, CaseIterable {
    case glass, bare, shade, night, paper, cream, apricot, rose, lilac, forest, ocean, crimson
    var title: String { rawValue.capitalized }

    init(from decoder: Decoder) throws {
        let s = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: s) ?? (s == "ink" ? .night : .glass)
    }

    struct Palette { var top: RGB, bottom: RGB, text: RGB, accent: RGB, light: Bool }
    /// The very colours of Cooper's tiles, so desktop and dock match.
    var palette: Palette? {
        func p(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ light: Bool) -> Palette {
            func rgb(_ v: Int) -> RGB { RGB(Float(v >> 16 & 255), Float(v >> 8 & 255), Float(v & 255)) / 255 }
            return Palette(top: rgb(a), bottom: rgb(b), text: rgb(c), accent: rgb(d), light: light)
        }
        switch self {
        case .glass, .bare, .shade: return nil
        case .night: return p(0x1B1C20, 0x0D0E11, 0xFFFFFF, 0xFF9F2E, false)
        case .paper: return p(0xFFFFFF, 0xF1F1EE, 0x17181A, 0xF0453A, true)
        case .cream: return p(0xFBE8CF, 0xF6DDBB, 0x2B2118, 0xC2571A, true)
        case .apricot: return p(0xFFC27A, 0xFFA85A, 0x2A1706, 0x8A2F00, true)
        case .rose: return p(0xF8B4AC, 0xF29D95, 0x331312, 0x9B1C31, true)
        case .lilac: return p(0xCDBBF2, 0xBBA5EA, 0x1F1638, 0x5B2BC4, true)
        case .forest: return p(0x17302A, 0x0C1D19, 0xF1FFF8, 0x35D07F, false)
        case .ocean: return p(0x1C3157, 0x101D38, 0xF2F7FF, 0x45C4FF, false)
        case .crimson: return p(0x8E1220, 0x5F0914, 0xFFF1F1, 0xFFB054, false)
        }
    }
}

extension Color { init(_ c: RGB) { self.init(red: Double(c.x), green: Double(c.y), blue: Double(c.z)) } }

enum WidgetColour: String, Codable, CaseIterable {
    case auto, sun, coral, rose, violet, sky, mint, white
    var title: String { self == .auto ? "Automatic" : rawValue.capitalized }
    var rgb: RGB? {
        switch self {
        case .auto: return nil
        case .sun: return [1.00, 0.78, 0.36]
        case .coral: return [1.00, 0.52, 0.38]
        case .rose: return [1.00, 0.50, 0.66]
        case .violet: return [0.72, 0.62, 1.00]
        case .sky: return [0.45, 0.76, 1.00]
        case .mint: return [0.42, 0.92, 0.68]
        case .white: return [1, 1, 1]
        }
    }
}

enum WidgetType: String, Codable, CaseIterable {
    case standard, rounded, serif, mono
    var title: String { rawValue.capitalized }
    var design: Font.Design { [.standard: .default, .rounded: .rounded, .serif: .serif, .mono: .monospaced][self]! }
}

struct WidgetLook: Codable, Equatable {
    var style = WidgetStyle.glass, colour = WidgetColour.auto, type = WidgetType.standard
}

/// One widget on the desktop. `x` and `y` are its top left, from the top left of the main screen's free area.
struct WidgetItem: Codable, Equatable, Identifiable {
    var id = UUID()
    var design: Design
    var look = WidgetLook()
    var x = 0.0, y = 0.0
    /// What a note says, and which of the user's pictures a photo shows.
    var text: String?, picture: String?
    var frame: CGRect { CGRect(origin: CGPoint(x: x, y: y), size: design.size.points) }
}

/// Where a widget goes on a screen of any size.
struct Spot {
    enum Across { case left(Double), right(Double), middle(Double) }
    enum Down { case top(Double), bottom(Double) }
    var across: Across, down: Down
    func origin(_ s: CGSize, in area: CGSize) -> CGPoint {
        let x: Double, y: Double
        switch across { case .left(let d): x = d; case .right(let d): x = area.width - d - s.width; case .middle(let d): x = area.width / 2 + d }
        switch down { case .top(let d): y = d; case .bottom(let d): y = area.height - d - s.height }
        return CGPoint(x: min(max(0, x), area.width - s.width).rounded(), y: min(max(0, y), area.height - s.height).rounded())
    }
}

/// Widgets made to go with a picture: two styles from its main colour, and the user's other pictures in the photo widgets.
enum Match {
    /// The style most widgets wear, and the one that stands out.
    static func styles(for c: RGB?) -> (main: WidgetStyle, accent: WidgetStyle) {
        guard let c else { return (.night, .paper) }
        let top = max(c.x, c.y, c.z), low = min(c.x, c.y, c.z), span = top - low
        guard top > 0.06, span / top > 0.18 else { return (.night, .paper) }
        var h: Float = top == c.x ? (c.y - c.z) / span : top == c.y ? 2 + (c.z - c.x) / span : 4 + (c.x - c.y) / span
        h = (h < 0 ? h + 6 : h) * 60
        switch h {
        case ..<16, 345...: return (.night, .crimson)
        case ..<70: return (.night, .apricot)
        case ..<170: return (.forest, .cream)
        case ..<250: return (.ocean, .paper)
        case ..<295: return (.night, .lilac)
        default: return (.night, .rose)
        }
    }

    static func widgets(for colour: RGB?, photos: [String], in area: CGSize) -> [WidgetItem] {
        let (main, accent) = styles(for: colour)
        var all: [(Design, WidgetStyle, Spot.Across, Spot.Down, String?)] = [
            (.neon, main, .left(36), .top(36), nil), (.cassette, accent, .left(36), .top(216), nil),
            (.hourglass, main, .left(36), .top(396), nil), (.charge, accent, .left(216), .top(396), nil),
            (.weatherNow, accent, .right(36), .top(36), nil), (.revs, main, .right(36), .top(216), nil)]
        if let p = photos.first { all.append((.photo, main, .right(216), .top(36), p)) }
        if photos.count > 1 { all.append((.photo, main, .right(216), .top(216), photos[1])) }
        if photos.count > 2 { all.append((.photoWide, main, .right(36), .top(396), photos[2])) }
        return all.map { d, style, across, down, picture in
            let o = Spot(across: across, down: down).origin(d.size.points, in: area)
            return WidgetItem(design: d, look: WidgetLook(style: style), x: o.x, y: o.y, picture: picture)
        }
    }
}

enum Arranger {
    static let step = 180.0, margin = 36.0, gap = 16.0

    /// The first free place, down each column from the left.
    static func free(_ size: CGSize, among taken: [CGRect], in area: CGSize) -> CGPoint {
        for x in stride(from: margin, through: max(margin, area.width - size.width - margin), by: step / 2) {
            for y in stride(from: margin, through: max(margin, area.height - size.height - 110), by: step / 2) {
                let r = CGRect(origin: CGPoint(x: x, y: y), size: size).insetBy(dx: -gap + 1, dy: -gap + 1)
                if !taken.contains(where: { $0.intersects(r) }) { return CGPoint(x: x, y: y) }
            }
        }
        return CGPoint(x: margin, y: margin)
    }

    /// Lines a dropped widget up with its neighbours, or else with the grid, when it is close.
    static func snap(_ r: CGRect, to others: [CGRect]) -> CGPoint {
        func near(_ v: Double, _ marks: [Double]) -> Double {
            marks.min { abs($0 - v) < abs($1 - v) }.flatMap { abs($0 - v) <= 14 ? $0 : nil } ?? v
        }
        let grid = { (v: Double) in margin + ((v - margin) / (step / 2)).rounded() * step / 2 }
        var xs: [Double] = [], ys: [Double] = []
        for o in others {
            xs += [o.minX, o.maxX + gap, o.minX - gap - r.width, o.maxX - r.width]
            ys += [o.minY, o.maxY + gap, o.minY - gap - r.height, o.maxY - r.height]
        }
        // A neighbour wins over the grid.
        let x = near(r.minX, xs), y = near(r.minY, ys)
        return CGPoint(x: x != r.minX ? x : xs.contains(r.minX) ? x : near(r.minX, [grid(r.minX)]),
                       y: y != r.minY ? y : ys.contains(r.minY) ? y : near(r.minY, [grid(r.minY)]))
    }

    /// A tidy desktop picked at random: places that go together, no design twice, one colour and typeface throughout.
    static func surprise(in area: CGSize) -> [WidgetItem] {
        typealias S = (WidgetSize, Spot.Across, Spot.Down)
        let plans: [[S]] = [
            [(.medium, .left(36), .top(36)), (.small, .left(36), .top(216)), (.small, .left(216), .top(216)), (.strip, .left(36), .top(396))],
            [(.medium, .middle(-352), .top(60)), (.medium, .middle(8), .top(60)), (.strip, .middle(-172), .top(240))],
            [(.medium, .left(36), .bottom(130)), (.small, .left(396), .bottom(130)), (.small, .left(576), .bottom(130)), (.strip, .left(36), .bottom(310))],
            [(.medium, .left(36), .top(36)), (.strip, .left(36), .top(216)), (.medium, .left(36), .top(306)), (.small, .left(36), .top(486)), (.small, .left(216), .top(486))],
            [(.small, .middle(-352), .top(60)), (.small, .middle(-172), .top(60)), (.small, .middle(8), .top(60)), (.small, .middle(188), .top(60)), (.strip, .middle(-172), .top(240))],
        ]
        let colour = WidgetColour.allCases.randomElement()!, type = WidgetType.allCases.randomElement()!
        let main = WidgetStyle.allCases.randomElement()!, other = Bool.random() ? main : WidgetStyle.allCases.randomElement()!
        var used = Set<Design>(), groups = Set<WidgetGroup>()
        return plans.randomElement()!.enumerated().compactMap { i, s in
            let open = Design.allCases.filter { $0.size == s.0 && !used.contains($0) && !$0.isPersonal }
            guard let d = (open.filter { !groups.contains($0.group) }.randomElement() ?? open.randomElement()) else { return nil }
            used.insert(d); groups.insert(d.group)
            let at = Spot(across: s.1, down: s.2).origin(d.size.points, in: area)
            return WidgetItem(design: d, look: WidgetLook(style: i % 3 == 1 ? other : main, colour: colour, type: type), x: at.x, y: at.y)
        }
    }
}
