import AppKit
import NublooCore
import SwiftUI

// Widgets as small real things, after Cooper's: the same flip clock, tear-off pad, record player, rev counter, glass,
// memory stick and hard disk, drawn for the desktop. `h` is the height each was drawn for.

private let h: CGFloat = 164
private let metal = LinearGradient(colors: [Color(white: 0.95), Color(white: 0.42), Color(white: 0.85)], startPoint: .topLeading, endPoint: .bottomTrailing)
/// The accent, or a warning colour when something is nearly full.
private func heat(_ v: Double, _ tone: Tone, lit: Bool = false) -> Color { v > 0.92 ? Color(red: 1, green: 0.27, blue: 0.23) : lit ? tone.lit : tone.accent }

/// Hours and minutes as this Mac shows them, 12 or 24 hours. `half` is AM or PM, empty on a 24-hour clock.
func clockParts(_ date: Date) -> (h: String, m: String, half: String) {
    let c = Calendar.current.dateComponents([.hour, .minute], from: date), hour = c.hour ?? 0
    let twelve = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current)?.contains("a") ?? false
    return (String(format: "%02d", twelve ? (hour + 11) % 12 + 1 : hour), String(format: "%02d", c.minute ?? 0), twelve ? (hour < 12 ? "AM" : "PM") : "")
}

// MARK: - Flip clock

@MainActor
private final class FlapBox: ObservableObject {
    @Published var old = ""
    @Published var new = ""
    @Published var turned = 1.0
    func set(_ v: String) {
        guard v != new else { return }
        if new.isEmpty { old = v; new = v; return }
        old = new; new = v; turned = 0
        withAnimation(.easeIn(duration: 0.55)) { turned = 1 }
    }
}

private struct Flap: View, Animatable {
    let old: String, new: String
    var turned: Double
    let w: CGFloat, h: CGFloat, tone: Tone, note: String
    var animatableData: Double { get { turned } set { turned = newValue } }

    private func half(_ s: String, top: Bool) -> some View {
        let card: [Color] = tone.neutral ? (top ? [Color(white: 0.27), Color(white: 0.20)] : [Color(white: 0.16), Color(white: 0.23)])
            : !tone.light ? (top ? [.white.opacity(0.22), .white.opacity(0.15)] : [.white.opacity(0.09), .white.opacity(0.16)])
            : (top ? [.white.opacity(0.85), .white.opacity(0.62)] : [.white.opacity(0.42), .white.opacity(0.66)])
        return ZStack {
            VStack(spacing: 0) {
                LinearGradient(colors: top ? card : [.clear], startPoint: .top, endPoint: .bottom)
                LinearGradient(colors: top ? [.clear] : card, startPoint: .top, endPoint: .bottom)
            }
            Text(s).font(.system(size: h * 0.80, weight: .bold)).monospacedDigit().kerning(-h * 0.02).foregroundStyle(tone.neutral ? .white : tone.ink).fixedSize()
            if top, !note.isEmpty {
                Text(note).font(.system(size: h * 0.12, weight: .heavy)).foregroundStyle(tone.accent).padding(h * 0.08).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .frame(width: w, height: h)
        .clipShape(RoundedRectangle(cornerRadius: h * 0.14, style: .continuous))
        .mask(alignment: top ? .top : .bottom) { Rectangle().frame(height: h / 2) }
    }

    var body: some View {
        ZStack {
            half(new, top: true)
            half(old, top: false).opacity(turned < 1 ? 1 : 0)
            half(new, top: false).rotation3DEffect(.degrees(turned < 0.5 ? 90 : 90 * (1 - turned) * 2), axis: (1, 0, 0), perspective: 0.4).opacity(turned >= 0.5 ? 1 : 0)
            half(old, top: true).rotation3DEffect(.degrees(-180 * min(turned, 0.5)), axis: (1, 0, 0), perspective: 0.4).opacity(turned < 0.5 ? 1 : 0)
            // the split, and the two pins the flaps turn on
            Rectangle().fill(.black.opacity(tone.light ? 0.28 : 0.7)).frame(width: w, height: h * 0.018)
            HStack { pin; Spacer(minLength: 0); pin }.frame(width: w)
        }.frame(width: w, height: h)
    }
    private var pin: some View { RoundedRectangle(cornerRadius: h * 0.02).fill(tone.light ? tone.ink.opacity(0.45) : Color(white: 0.52)).frame(width: h * 0.045, height: h * 0.17) }
}

private struct FlapUnit: View {
    let value: String, tone: Tone
    var note = ""
    @StateObject private var box = FlapBox()
    var body: some View {
        Flap(old: box.old.isEmpty ? value : box.old, new: box.new.isEmpty ? value : box.new, turned: box.turned, w: 152, h: 136, tone: tone, note: note)
            .onAppear { box.set(value) }.onChange(of: value) { _, v in box.set(v) }
    }
}

struct FlipClock: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        TimelineView(.everyMinute) { line in
            let t = clockParts(world.now(line.date))
            HStack(spacing: 11) {
                FlapUnit(value: t.half.isEmpty ? t.h : String(Int(t.h) ?? 0), tone: tone, note: t.half)
                FlapUnit(value: t.m, tone: tone)
            }
        }
    }
}

// MARK: - Watch

/// A steel watch: a recessed dial, a minute track, tapered hands and a date window.
struct Watch: View {
    @ObservedObject var world: World; let tone: Tone
    private struct Hand: Shape {
        let length: CGFloat, wide: CGFloat, tail: CGFloat
        func path(in r: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: r.midX - wide * 0.30, y: r.midY + tail)); p.addLine(to: CGPoint(x: r.midX - wide / 2, y: r.midY - length * 0.55))
            p.addLine(to: CGPoint(x: r.midX, y: r.midY - length)); p.addLine(to: CGPoint(x: r.midX + wide / 2, y: r.midY - length * 0.55))
            p.addLine(to: CGPoint(x: r.midX + wide * 0.30, y: r.midY + tail)); p.closeSubpath()
            return p
        }
    }
    var body: some View {
        // Only the second hand is drawn every second; the rest waits for the minute.
        TimelineView(.everyMinute) { line in
            let c = Calendar.current.dateComponents([.hour, .minute, .day], from: world.now(line.date))
            let m = Double(c.minute!), hr = Double(c.hour! % 12) + m / 60, r: CGFloat = 76
            ZStack {
                Circle().fill(RadialGradient(colors: tone.light ? [.white, tone.ink.opacity(0.07)] : [.white.opacity(0.16), .black.opacity(0.35)],
                                             center: UnitPoint(x: 0.4, y: 0.3), startRadius: 0, endRadius: 98))
                Circle().strokeBorder(metal, lineWidth: 6)
                Circle().strokeBorder(.black.opacity(0.35), lineWidth: 1).padding(6)
                Canvas { g, size in
                    let mid = CGPoint(x: size.width / 2, y: size.height / 2)
                    func at(_ turn: Double, _ d: CGFloat) -> CGPoint { CGPoint(x: mid.x + sin(turn * 2 * .pi) * d, y: mid.y - cos(turn * 2 * .pi) * d) }
                    func mark(_ i: Double, _ a: CGFloat, _ b: CGFloat, _ w: CGFloat, _ o: Double) {
                        var p = Path(); p.move(to: at(i, a)); p.addLine(to: at(i, b)); g.stroke(p, with: .color(tone.ink.opacity(o)), lineWidth: w)
                    }
                    for i in 0..<60 where i % 5 != 0 { mark(Double(i) / 60, r * 0.92, r * 0.86, 1.3, 0.35) }
                    for i in 0..<12 where i != 3 { let q = i % 3 == 0; mark(Double(i) / 12, r * 0.91, r * (q ? 0.68 : 0.76), q ? 6.5 : 4, q ? 1 : 0.7) }
                }
                Text("\(c.day!)").font(.system(size: 17, weight: .bold)).monospacedDigit().foregroundStyle(tone.onAccent).frame(width: 28, height: 22)
                    .background(tone.accent, in: RoundedRectangle(cornerRadius: 5)).offset(x: 48)
                Group {
                    Hand(length: 42, wide: 11, tail: 9).fill(tone.ink).rotationEffect(.degrees(hr * 30))
                    Hand(length: 63, wide: 8.5, tail: 10).fill(tone.ink).rotationEffect(.degrees(m * 6))
                }.shadow(color: .black.opacity(0.35), radius: 2, y: 2)
                TimelineView(.periodic(from: .now, by: 1)) { tick in
                    let s = Double(world.fixed == nil ? Calendar.current.component(.second, from: tick.date) : 24)
                    Capsule().fill(tone.accent).frame(width: 2.6, height: 80).offset(y: -25).rotationEffect(.degrees(s * 6))
                }
                Circle().fill(tone.accent).frame(width: 13); Circle().fill(.black.opacity(0.5)).frame(width: 4.5)
            }
        }
    }
}

// MARK: - LED sign

/// The bottom row fills up with the seconds.
struct LEDClock: View {
    @ObservedObject var world: World; let tone: Tone
    private static let digits: [Character: [String]] = [
        "0": ["###", "#.#", "#.#", "#.#", "###"], "1": [".#.", "##.", ".#.", ".#.", "###"], "2": ["###", "..#", "###", "#..", "###"],
        "3": ["###", "..#", "###", "..#", "###"], "4": ["#.#", "#.#", "###", "..#", "..#"], "5": ["###", "#..", "###", "..#", "###"],
        "6": ["###", "#..", "###", "#.#", "###"], "7": ["###", "..#", "..#", ".#.", ".#."], "8": ["###", "#.#", "###", "#.#", "###"], "9": ["###", "#.#", "###", "..#", "###"],
        ":": [".", "#", ".", "#", "."],
    ]
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { line in
            let now = world.now(line.date), t = clockParts(now), sec = world.fixed == nil ? Calendar.current.component(.second, from: now) : 38
            Canvas { g, size in
                let rows = 9, cols = 19, cell = min(size.width / 20, size.height / 9.6)
                let ox = (size.width - cell * CGFloat(cols)) / 2, oy = (size.height - cell * CGFloat(rows)) / 2
                func dot(_ r: Int, _ c: Int) -> Path { Path(ellipseIn: CGRect(x: ox + cell * (CGFloat(c) + 0.12), y: oy + cell * (CGFloat(r) + 0.12), width: cell * 0.76, height: cell * 0.76)) }
                var on = Path(), off = Path(), seconds = Path(), lit = Set<Int>(), x = 1
                for ch in "\(t.h):\(t.m)" {
                    let shape = Self.digits[ch]!
                    for (r, l) in shape.enumerated() { for (c, d) in l.enumerated() where d == "#" && (ch != ":" || sec % 2 == 0) { lit.insert((r + 1) * cols + x + c) } }
                    x += shape[0].count + 1
                }
                for r in 0..<rows { for c in 0..<cols {
                    if lit.contains(r * cols + c) { on.addPath(dot(r, c)) } else if r == rows - 1, c * 60 < (sec + 1) * cols { seconds.addPath(dot(r, c)) } else { off.addPath(dot(r, c)) }
                } }
                g.fill(off, with: .color(tone.ink.opacity(0.09)))
                g.drawLayer { l in l.addFilter(.blur(radius: cell * 0.55)); l.fill(on, with: .color(tone.accent.opacity(tone.light ? 0.35 : 0.9))) }
                g.fill(on, with: .color(tone.accent)); g.fill(seconds, with: .color(tone.accent.opacity(0.45)))
            }
        }
    }
}

// MARK: - Calendar

/// A pad you tear a page from every day.
struct TearOff: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        TimelineView(.everyMinute) { line in
            let now = world.now(line.date)
            ZStack {
                VStack(spacing: 0) {
                    Text(now.formatted(.dateTime.weekday(.abbreviated)).uppercased()).font(.system(size: 29, weight: .heavy)).kerning(3).foregroundStyle(tone.onAccent)
                        .frame(maxWidth: .infinity).frame(height: 51)
                        .background(LinearGradient(colors: [tone.accent.opacity(0.86), tone.accent], startPoint: .top, endPoint: .bottom))
                        .overlay(alignment: .top) { HStack { ring; Spacer(); ring }.padding(.horizontal, 32).offset(y: -4) }
                    Text(now, format: .dateTime.day()).font(.system(size: 92, weight: .bold)).monospacedDigit().kerning(-2.5).frame(maxHeight: .infinity).offset(y: -3)
                }
                // the corner that lifts, and the page under it
                Canvas { g, s in
                    let k: CGFloat = 40, a = CGPoint(x: s.width - k, y: s.height), b = CGPoint(x: s.width, y: s.height - k)
                    var under = Path(); under.move(to: a); under.addLine(to: b); under.addLine(to: CGPoint(x: s.width, y: s.height)); under.closeSubpath()
                    g.fill(under, with: .color(tone.accent.opacity(0.45)))
                    var fold = Path(); fold.move(to: a); fold.addLine(to: b)
                    fold.addQuadCurve(to: CGPoint(x: s.width - k * 0.82, y: s.height - k * 0.82), control: CGPoint(x: s.width - k * 0.35, y: s.height - k))
                    fold.addQuadCurve(to: a, control: CGPoint(x: s.width - k, y: s.height - k * 0.35))
                    g.drawLayer { l in
                        l.addFilter(.shadow(color: .black.opacity(0.35), radius: 5, x: -1.6, y: -1.6))
                        l.fill(fold, with: .linearGradient(Gradient(colors: tone.light ? [.white, Color(white: 0.80)] : [Color(white: 0.55), Color(white: 0.28)]),
                                                           startPoint: CGPoint(x: s.width - k * 0.8, y: s.height - k * 0.8), endPoint: CGPoint(x: s.width - k * 0.4, y: s.height - k * 0.4)))
                    }
                }
            }
        }
    }
    private var ring: some View {
        Capsule().fill(LinearGradient(colors: [Color(white: 0.97), Color(white: 0.55)], startPoint: .leading, endPoint: .trailing)).frame(width: 7, height: 19).shadow(color: .black.opacity(0.4), radius: 1, y: 1)
    }
}

/// What is left of the month, with its weeks as a wall calendar has them.
struct MonthLeft: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        TimelineView(.everyMinute) { line in
            let c = Calendar.current, now = world.now(line.date), days = c.range(of: .day, in: .month, for: now)!.count, today = c.component(.day, from: now)
            let first = c.date(from: c.dateComponents([.year, .month], from: now))!, lead = (c.component(.weekday, from: first) - c.firstWeekday + 7) % 7
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: -2) {
                    Text(now.formatted(.dateTime.month(.abbreviated)).uppercased()).font(.system(size: 24, weight: .heavy)).kerning(2).foregroundStyle(tone.accent)
                    Text("\(days - today)").font(.system(size: 66, weight: .bold)).monospacedDigit()
                    Text(days - today == 1 ? "day left" : "days left").font(.system(size: 18, weight: .semibold)).foregroundStyle(tone.soft)
                }.lineLimit(1).fixedSize()
                Spacer(minLength: 0)
                Canvas { g, size in
                    let rows = (lead + days + 6) / 7, cell = min(size.width / 7, size.height / CGFloat(rows)), oy = (size.height - cell * CGFloat(rows)) / 2, ox = size.width - cell * 7
                    for d in 1...days {
                        let i = lead + d - 1, r = CGRect(x: ox + cell * (CGFloat(i % 7) + 0.09), y: oy + cell * (CGFloat(i / 7) + 0.09), width: cell * 0.82, height: cell * 0.82)
                        let p = Path(roundedRect: d == today ? r.insetBy(dx: -cell * 0.07, dy: -cell * 0.07) : r, cornerRadius: cell * 0.26)
                        if d == today { g.drawLayer { l in l.addFilter(.blur(radius: cell * 0.35)); l.fill(p, with: .color(tone.accent)) } }
                        g.fill(p, with: .color(d == today ? tone.accent : d < today ? tone.accent.opacity(0.22 + 0.40 * Double(d) / Double(today)) : tone.ink.opacity(0.13)))
                    }
                }.frame(width: 172, height: 128)
            }
        }
    }
}

// MARK: - Sky

/// The real sky over hills: the sun or moon where it is now, with the clouds, rain or snow of the moment.
struct SkyWindow: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        TimelineView(.everyMinute) { line in
            let now = world.now(line.date), start = Calendar.current.startOfDay(for: now), times = world.sunTimes(on: now)
            let rise = times.rise ?? start.addingTimeInterval(6.5 * 3600), set = times.set ?? start.addingTimeInterval(19 * 3600)
            let day = now >= rise && now < set, long = max(1, set.timeIntervalSince(rise))
            // 0 at sunrise, 1 at sunset; at night the moon makes the same trip
            let at = day ? now.timeIntervalSince(rise) / long : (now >= set ? now.timeIntervalSince(set) : 86400 - set.timeIntervalSince(now)) / max(1, 86400 - long)
            ZStack {
                picture(at: min(max(at, 0), 1), day: day, low: day ? at < 0.14 || at > 0.86 : at < 0.07 || at > 0.93, code: world.weather?.code ?? 0)
                VStack(alignment: .leading, spacing: 0) {
                    Text(world.weather.map { degrees($0.temperature) } ?? "–").font(.system(size: 68, weight: .bold)).tracking(-2)
                    if let w = world.weather { Text(w.words).font(.system(size: 17, weight: .bold)) }
                    Spacer(minLength: 0)
                    HStack {
                        Label((day ? set : now < rise ? rise : rise.addingTimeInterval(86400)).formatted(date: .omitted, time: .shortened), systemImage: day ? "sunset.fill" : "sunrise.fill")
                        Spacer()
                        Text(world.place?.name ?? "")
                    }.font(.system(size: 16, weight: .bold)).lineLimit(1)
                }.foregroundStyle(.white).shadow(color: .black.opacity(0.4), radius: 2, y: 1).padding(.horizontal, 22).padding(.top, 8).padding(.bottom, 14)
            }
        }
    }

    private func picture(at: Double, day: Bool, low: Bool, code: Int) -> some View {
        let cloudy = code >= 2, snow = (71...77).contains(code) || code == 85 || code == 86, wet = code >= 51 && !snow, grey = code >= 3
        let night = !day && !low
        let sky: [Color] = night ? [Color(red: 0.03, green: 0.05, blue: 0.17), Color(red: 0.20, green: 0.20, blue: 0.45)]
            : low ? [Color(red: 0.27, green: 0.30, blue: 0.62), Color(red: 0.95, green: 0.50, blue: 0.45), Color(red: 1.0, green: 0.76, blue: 0.45)]
            : grey ? [Color(red: 0.42, green: 0.54, blue: 0.68), Color(red: 0.74, green: 0.81, blue: 0.87)] : [Color(red: 0.13, green: 0.45, blue: 0.90), Color(red: 0.60, green: 0.84, blue: 1.0)]
        let far = night ? Color(red: 0.12, green: 0.15, blue: 0.34) : low ? Color(red: 0.56, green: 0.32, blue: 0.46) : Color(red: 0.36, green: 0.62, blue: 0.62)
        let near = night ? Color(red: 0.05, green: 0.08, blue: 0.20) : low ? Color(red: 0.27, green: 0.17, blue: 0.33) : Color(red: 0.13, green: 0.40, blue: 0.36)
        return ZStack {
            LinearGradient(colors: sky, startPoint: .top, endPoint: .bottom)
            Canvas { g, size in
                func spot(_ t: Double) -> CGPoint { CGPoint(x: size.width * (0.47 + 0.46 * t), y: size.height * (0.80 - 0.56 * sin(.pi * t))) }
                func oval(_ c: CGPoint, _ rx: CGFloat, _ ry: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - rx, y: c.y - ry, width: rx * 2, height: ry * 2)) }
                if night { for i in 0..<44 { let r = 0.7 + 0.5 * Double(i % 3); g.fill(oval(CGPoint(x: size.width * Double((i * 73) % 101) / 101, y: size.height * Double((i * 37) % 89) / 130), r, r), with: .color(.white.opacity(0.35 + Double(i % 4) * 0.18))) } }
                var arc = Path(); arc.move(to: spot(0)); for i in 1...30 { arc.addLine(to: spot(Double(i) / 30)) }
                g.stroke(arc, with: .color(.white.opacity(0.30)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, dash: [0.1, 8]))
                let p = spot(at), r = h * 0.12
                for (k, a) in [(3.4, 0.10), (2.3, 0.18), (1.5, 0.32)] { g.fill(oval(p, r * k, r * k), with: .color((day ? Color(red: 1, green: 0.9, blue: 0.55) : .white).opacity(day ? a : a * 0.45))) }
                g.fill(oval(p, r, r), with: .radialGradient(Gradient(colors: day ? [Color(red: 1, green: 0.98, blue: 0.80), Color(red: 1, green: 0.80, blue: 0.28)] : [.white, Color(white: 0.78)]),
                                                            center: CGPoint(x: p.x - r * 0.3, y: p.y - r * 0.3), startRadius: 0, endRadius: r * 1.4))
                if !day { for (dx, dy, k) in [(0.30, -0.20, 0.22), (-0.25, 0.30, 0.16), (0.10, 0.45, 0.12)] { g.fill(oval(CGPoint(x: p.x + r * dx, y: p.y + r * dy), r * k, r * k), with: .color(.black.opacity(0.13))) } }
                if cloudy {
                    for (x, y, s) in [(0.56, 0.20, 0.55), (0.88, 0.32, 0.75), (0.30, 0.13, 0.42)] {
                        var cloud = Path()
                        for (dx, dy, w) in [(-0.20, 0.04, 0.11), (-0.06, -0.03, 0.16), (0.12, 0.0, 0.13), (0.24, 0.06, 0.08)] { cloud.addPath(oval(CGPoint(x: size.width * x + dx * h * s, y: size.height * y + dy * h * s), w * h * s, w * h * s)) }
                        cloud.addPath(Path(roundedRect: CGRect(x: size.width * x - 0.30 * h * s, y: size.height * y + 0.02 * h * s, width: 0.62 * h * s, height: 0.13 * h * s), cornerRadius: 0.065 * h * s))
                        g.fill(cloud, with: .linearGradient(Gradient(colors: !day ? [Color(white: 0.52), Color(white: 0.30)] : wet ? [Color(white: 0.80), Color(white: 0.56)] : [.white, Color(white: 0.86)]),
                                                            startPoint: CGPoint(x: 0, y: size.height * y - 0.2 * h * s), endPoint: CGPoint(x: 0, y: size.height * y + 0.16 * h * s)))
                    }
                }
                for (base, tall, shift, c) in [(0.74, 0.10, 0.4, far), (0.88, 0.09, 2.6, near)] {
                    var hill = Path(); hill.move(to: CGPoint(x: 0, y: size.height))
                    for i in 0...40 { let u = Double(i) / 40; hill.addLine(to: CGPoint(x: size.width * u, y: size.height * (base - tall * sin(u * 5.2 + shift)))) }
                    hill.addLine(to: CGPoint(x: size.width, y: size.height)); hill.closeSubpath(); g.fill(hill, with: .color(c))
                }
                if wet || snow {
                    for i in 0..<40 {
                        let x = size.width * Double((i * 61) % 103) / 103, y = size.height * (0.2 + 0.75 * Double((i * 47) % 97) / 97)
                        if snow { g.fill(oval(CGPoint(x: x, y: y), 2.4, 2.4), with: .color(.white.opacity(0.9))) } else {
                            var d = Path(); d.move(to: CGPoint(x: x, y: y)); d.addLine(to: CGPoint(x: x - 4, y: y + 15)); g.stroke(d, with: .color(.white.opacity(0.5)), lineWidth: 1.8)
                        }
                    }
                }
            }
        }
    }
}

/// Now, and where it sits between the day's low and high.
struct Thermometer: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        if let w = world.weather {
            let at = max(0, min(1, (w.temperature - w.low) / max(w.high - w.low, 0.1)))
            VStack(spacing: 4) {
                HStack(spacing: 0) {
                    ZStack {
                        Circle().fill(RadialGradient(colors: [tone.accent.opacity(0.42), .clear], center: .center, startRadius: 0, endRadius: 48)).frame(width: 96, height: 96)
                        Image(systemName: w.symbol(night: world.night(at: world.now()))).symbolRenderingMode(.multicolor).font(.system(size: 46)).shadow(color: .black.opacity(0.25), radius: 4, y: 3)
                    }.frame(width: 80, height: 74)
                    Spacer(minLength: 0)
                    HStack(spacing: 6) {
                        ZStack(alignment: .bottom) {
                            Capsule().fill(LinearGradient(colors: [Color(red: 1, green: 0.42, blue: 0.30), Color(red: 1, green: 0.80, blue: 0.32), Color(red: 0.36, green: 0.76, blue: 1)], startPoint: .top, endPoint: .bottom)).frame(width: 8)
                            Circle().fill(.white).overlay(Circle().strokeBorder(.black.opacity(0.35), lineWidth: 2)).frame(width: 15, height: 15).offset(y: -51 * at)
                        }.frame(width: 15, height: 66)
                        VStack(alignment: .leading) { Text(degrees(w.high)); Spacer(minLength: 0); Text(degrees(w.low)).foregroundStyle(tone.soft) }.font(.system(size: 17, weight: .bold)).fixedSize(horizontal: true, vertical: false).frame(height: 72)
                    }
                }
                Text(degrees(w.temperature)).font(.system(size: 60, weight: .bold)).tracking(-2).frame(height: 56)
            }.padding(.horizontal, 14).padding(.top, 4)
        } else { WeatherMissing(world: world, tone: tone).padding(18) }
    }
}

// MARK: - Music

/// The song as a sound wave, filled up to where it is; click to jump.
struct Wave: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        if let t = world.track {
            TimelineView(.animation(minimumInterval: 1, paused: !t.playing)) { line in
                let at = t.duration > 0 ? (world.fixed == nil ? t.position(at: line.date) : 82) / t.duration : 0
                GeometryReader { g in
                    Canvas { c, s in
                        // the same song always gets the same wave
                        var seed = t.title.unicodeScalars.reduce(UInt64(7)) { $0 &* 31 &+ UInt64($1.value) }
                        let n = max(12, Int(s.width / 4.6)), step = s.width / CGFloat(n)
                        for i in 0..<n {
                            seed = seed &* 6364136223846793005 &+ 1442695040888963407
                            let u = Double(i) / Double(n - 1), swell = 0.45 + 0.55 * abs(sin(u * 9.4 + Double(seed % 7) * 0.05)), v = 0.16 + 0.84 * swell * (0.35 + 0.65 * Double(seed >> 40 & 255) / 255)
                            let tall = s.height * v
                            c.fill(Path(roundedRect: CGRect(x: step * (CGFloat(i) + 0.17), y: (s.height - tall) / 2, width: step * 0.66, height: tall), cornerRadius: step * 0.33),
                                   with: .color((Double(i) + 0.5) / Double(n) <= at ? tone.accent : tone.ink.opacity(0.28)))
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { p in if t.duration > 0 { world.command("seek \(max(0, min(1, p.x / g.size.width)) * t.duration)") } }
                }
            }
        }
    }
}

/// The play button on a disc of the accent, with previous and next beside it.
struct RoundControls: View {
    @ObservedObject var world: World; let tone: Tone, size: CGFloat
    var body: some View {
        let playing = world.track?.playing == true
        HStack(spacing: size * 0.22) {
            side("backward.fill", "Previous", "previous")
            Button { world.command("toggle") } label: {
                Image(systemName: playing ? "pause.fill" : "play.fill").font(.system(size: size * 0.46, weight: .bold)).foregroundStyle(tone.onAccent)
                    .frame(width: size, height: size).background(tone.accent, in: Circle()).contentShape(Circle())
            }.buttonStyle(Springy()).accessibilityLabel(playing ? "Pause" : "Play")
            side("forward.fill", "Next", "next")
        }
    }
    private func side(_ symbol: String, _ label: String, _ command: String) -> some View {
        Button { world.command(command) } label: { Image(systemName: symbol).font(.system(size: size * 0.40, weight: .bold)).frame(width: size * 0.78, height: size).contentShape(Rectangle()) }
            .buttonStyle(Springy()).accessibilityLabel(label)
    }
}

struct Springy: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View { c.label.scaleEffect(c.isPressed ? 0.86 : 1).animation(.spring(duration: 0.25, bounce: 0.4), value: c.isPressed) }
}

/// The cover, its own colours behind it, and the song as a wave.
struct CoverPlayer: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        if let t = world.track {
            ZStack {
                Color.clear.overlay { Artwork(world: world, tone: tone).blur(radius: 46).saturation(1.3).opacity(tone.light ? 0.30 : 0.55) }.clipped().allowsHitTesting(false)
                if !tone.light { Color.black.opacity(0.30).allowsHitTesting(false) }
                VStack(spacing: 12) {
                    HStack(spacing: 14) {
                        Artwork(world: world, tone: tone).frame(width: 82, height: 82).clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous)).shadow(color: .black.opacity(0.4), radius: 7, y: 3)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(t.title).font(.system(size: 19, weight: .bold)).lineLimit(1)
                            Text(t.artist.isEmpty ? t.name : t.artist).font(.system(size: 14, weight: .semibold)).foregroundStyle(tone.soft).lineLimit(1)
                            RoundControls(world: world, tone: tone, size: 36).padding(.top, 5).padding(.leading, -6)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Wave(world: world, tone: tone).frame(height: 32)
                }.padding(18)
            }
        } else { NoMusic(tone: tone).padding(20) }
    }
}

/// A turntable. The arm moves in over the record as the song goes on, and rests beside it when paused.
struct Turntable: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        if let t = world.track {
            TimelineView(.animation(minimumInterval: 5, paused: !t.playing)) { line in
                let at = t.duration > 0 ? min(1, (world.fixed == nil ? t.position(at: line.date) : 82) / t.duration) : 0
                HStack(spacing: 14) {
                    ZStack(alignment: .topLeading) {
                        ZStack {
                            Circle().fill(Color(white: 0.02)).shadow(color: .black.opacity(0.5), radius: 5, y: 3)
                            if world.fixed != nil { Image(nsImage: Record.picture(world.cover)).resizable() } else { Turning(cover: world.cover, playing: t.playing) }
                            // the light stays where it is while the record turns
                            Circle().fill(AngularGradient(colors: [.clear, .white.opacity(0.26), .clear, .clear, .white.opacity(0.26), .clear, .clear], center: .center, angle: .degrees(20)))
                                .mask { Circle().strokeBorder(lineWidth: 43) }
                            Circle().fill(Color(white: 0.85)).frame(width: 7)
                        }.frame(width: 146, height: 146).offset(x: 8, y: 9).allowsHitTesting(false)
                        Circle().fill(RadialGradient(colors: [Color(white: 0.92), Color(white: 0.45)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 20)).frame(width: 32, height: 32).offset(x: 154, y: 11).shadow(color: .black.opacity(0.4), radius: 2, y: 1)
                        VStack(spacing: 0) {
                            Capsule().fill(LinearGradient(colors: [Color(white: 0.98), Color(white: 0.62)], startPoint: .leading, endPoint: .trailing)).frame(width: 6.5, height: 88)
                            RoundedRectangle(cornerRadius: 3).fill(tone.accent).frame(width: 14, height: 21)
                        }
                        .frame(width: 16).rotationEffect(.degrees(t.playing ? 22 + 15 * at : 3), anchor: .top).offset(x: 162, y: 27)
                        .shadow(color: .black.opacity(0.45), radius: 3, x: 1.5, y: 3).animation(.spring(duration: 0.8, bounce: 0.2), value: t.playing).allowsHitTesting(false)
                        Circle().fill(Color(white: 0.25)).frame(width: 11, height: 11).offset(x: 164.5, y: 21.5)
                    }.frame(width: 188, height: h, alignment: .topLeading)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(t.title).font(.system(size: 18, weight: .bold)).lineLimit(2)
                        Text(t.artist.isEmpty ? t.name : t.artist).font(.system(size: 13, weight: .semibold)).foregroundStyle(tone.soft).lineLimit(1)
                        RoundControls(world: world, tone: tone, size: 32).padding(.top, 10).padding(.leading, -6)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.padding(.trailing, 12)
            }
        } else { NoMusic(tone: tone).padding(20) }
    }
}

// MARK: - Battery

/// A battery cell, lying down, filled as far as the Mac's own.
struct CellShape: View {
    let level: Double, charging: Bool, tone: Tone
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, t = g.size.height, colour = level <= 0.2 && !charging ? Color(red: 1, green: 0.27, blue: 0.23) : tone.lit
            HStack(spacing: 0) {
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: t * 0.20, style: .continuous).fill(LinearGradient(colors: [Color(white: 0.13), Color(white: 0.24)], startPoint: .top, endPoint: .bottom))
                    RoundedRectangle(cornerRadius: t * 0.14, style: .continuous).fill(colour).frame(width: max(t * 0.28, (w - t * 0.34) * level)).padding(t * 0.09)
                        .shadow(color: colour.opacity(0.7), radius: 5)
                    // light along the top of a round thing, shade along its foot
                    RoundedRectangle(cornerRadius: t * 0.20, style: .continuous)
                        .fill(LinearGradient(stops: [.init(color: .white.opacity(0.10), location: 0), .init(color: .white.opacity(0.55), location: 0.20), .init(color: .white.opacity(0.04), location: 0.40), .init(color: .black.opacity(0.34), location: 1)], startPoint: .top, endPoint: .bottom))
                    RoundedRectangle(cornerRadius: t * 0.20, style: .continuous).strokeBorder(LinearGradient(colors: [Color(white: 0.85), Color(white: 0.40)], startPoint: .top, endPoint: .bottom), lineWidth: 2)
                    if charging { Image(systemName: "bolt.fill").font(.system(size: t * 0.46, weight: .bold)).foregroundStyle(.white).shadow(color: .black.opacity(0.6), radius: 3).frame(maxWidth: .infinity) }
                }.frame(width: w - t * 0.16)
                UnevenRoundedRectangle(bottomTrailingRadius: t * 0.08, topTrailingRadius: t * 0.08).fill(LinearGradient(colors: [Color(white: 0.95), Color(white: 0.45)], startPoint: .top, endPoint: .bottom)).frame(width: t * 0.12, height: t * 0.42)
            }.frame(width: w, alignment: .leading)
        }
    }
}

struct ChargeCell: View {
    @ObservedObject var stats: Stats; let tone: Tone
    var body: some View {
        if let b = stats.battery {
            VStack(alignment: .leading, spacing: 0) {
                CellShape(level: b.level, charging: b.charging || b.plugged, tone: tone).frame(height: 56)
                Spacer(minLength: 4)
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("\(Int((b.level * 100).rounded()))").font(.system(size: 46, weight: .bold)).monospacedDigit().tracking(-1); Text("%").font(.system(size: 22, weight: .bold)).foregroundStyle(tone.soft)
                }.frame(height: 42)
                Text(timeLeft(b)).font(.system(size: 13, weight: .semibold)).foregroundStyle(tone.soft).lineLimit(1).minimumScaleFactor(0.8)
            }.padding(18)
        } else { EmptyNote(symbol: "powerplug", title: "No battery", line: "This Mac runs from the wall", tone: tone).padding(18) }
    }
}

struct ChargeStrip: View {
    @ObservedObject var stats: Stats; let tone: Tone
    var body: some View {
        if let b = stats.battery {
            HStack(spacing: 14) {
                CellShape(level: b.level, charging: b.charging || b.plugged, tone: tone).frame(height: 46)
                VStack(alignment: .leading, spacing: -1) {
                    Text("\(Int((b.level * 100).rounded()))%").font(.system(size: 25, weight: .bold)).monospacedDigit()
                    Text(timeLeft(b)).font(.system(size: 12, weight: .semibold)).foregroundStyle(tone.soft).lineLimit(1)
                }.fixedSize()
            }.padding(.horizontal, 14)
        } else { HStack(spacing: 12) { Image(systemName: "powerplug").font(.system(size: 20)).foregroundStyle(tone.accent); Text("No battery in this Mac").font(.system(size: 14, weight: .bold)); Spacer() }.padding(.horizontal, 18) }
    }
}

// MARK: - System

private struct Needle: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(); let w = r.width * 0.035
        p.move(to: CGPoint(x: r.midX - w, y: r.midY + r.height * 0.09)); p.addLine(to: CGPoint(x: r.midX - w * 0.3, y: r.midY - r.height * 0.37))
        p.addLine(to: CGPoint(x: r.midX + w * 0.3, y: r.midY - r.height * 0.37)); p.addLine(to: CGPoint(x: r.midX + w, y: r.midY + r.height * 0.09)); p.closeSubpath()
        return p
    }
}

/// A rev counter with a red line.
struct Revs: View {
    let value: Double, name: String, tone: Tone, size: CGFloat
    var body: some View {
        let h = size, v = min(1, max(0, value))
        ZStack {
            Circle().fill(RadialGradient(colors: [tone.ink.opacity(0.13), tone.ink.opacity(0.02)], center: .center, startRadius: 0, endRadius: h * 0.44)).frame(width: h * 0.9, height: h * 0.9)
            Canvas { g, s in
                let mid = CGPoint(x: s.width / 2, y: s.height / 2), r = h * 0.43
                func at(_ t: Double, _ d: CGFloat) -> CGPoint { let a = (-135 + 270 * t) * .pi / 180; return CGPoint(x: mid.x + sin(a) * d, y: mid.y - cos(a) * d) }
                var red = Path(); for i in 0...10 { let q = at(0.8 + 0.02 * Double(i), r * 0.965); if i == 0 { red.move(to: q) } else { red.addLine(to: q) } }
                g.stroke(red, with: .color(.red), lineWidth: r * 0.07)
                for i in 0...20 {
                    let t = Double(i) / 20, big = i % 4 == 0
                    var p = Path(); p.move(to: at(t, r)); p.addLine(to: at(t, r * (big ? 0.78 : 0.88)))
                    g.stroke(p, with: .color(t >= 0.8 ? .red : tone.ink.opacity(big ? 1 : 0.5)), lineWidth: r * (big ? 0.065 : 0.035))
                }
            }
            Text("\(Int((v * 100).rounded()))").font(.system(size: h * 0.205, weight: .bold)).monospacedDigit().offset(y: h * 0.22)
            Text(name).font(.system(size: h * 0.09, weight: .heavy)).foregroundStyle(tone.soft).offset(y: h * 0.365)
            Needle().fill(tone.accent).rotationEffect(.degrees(-135 + 270 * v)).shadow(color: .black.opacity(0.5), radius: h * 0.02, y: h * 0.015).animation(.spring(duration: 0.4, bounce: 0.3), value: v)
            Circle().fill(LinearGradient(colors: [Color(white: 0.85), Color(white: 0.35)], startPoint: .top, endPoint: .bottom)).frame(width: h * 0.13)
        }.frame(width: h, height: h)
    }
}

struct RevCounter: View {
    @ObservedObject var stats: Stats; let tone: Tone
    var body: some View { Revs(value: stats.cpu, name: "CPU", tone: tone, size: h) }
}

struct Dashboard: View {
    @ObservedObject var stats: Stats; let tone: Tone
    var body: some View {
        HStack(spacing: -2) {
            Revs(value: stats.memory, name: "RAM", tone: tone, size: 98).offset(y: 14)
            Revs(value: stats.cpu, name: "CPU", tone: tone, size: 144).zIndex(1)
            Revs(value: stats.disk, name: "DISK", tone: tone, size: 98).offset(y: 14)
        }
    }
}

private struct Liquid: Shape {
    var level: Double, phase: Double
    var animatableData: AnimatablePair<Double, Double> { get { .init(level, phase) } set { level = newValue.first; phase = newValue.second } }
    func path(in r: CGRect) -> Path {
        var p = Path(); p.move(to: CGPoint(x: r.minX, y: r.maxY))
        for i in 0...24 { let u = Double(i) / 24; p.addLine(to: CGPoint(x: r.minX + r.width * u, y: r.maxY - r.height * level + r.height * 0.035 * sin(u * 2 * .pi * 1.3 + phase))) }
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.closeSubpath()
        return p
    }
}

/// Memory as a glass that fills up.
struct MemoryGlass: View {
    @ObservedObject var stats: Stats; let tone: Tone
    var body: some View {
        let v = stats.memory, c = heat(v, tone, lit: true), phase = v * 60   // the surface shifts only when the level does, so it is still most of the time
        ZStack {
            // smoked glass, so the white number reads at any level and in any colour
            Circle().fill(LinearGradient(colors: [Color(white: 0.10), Color(white: 0.20)], startPoint: .top, endPoint: .bottom))
            Liquid(level: min(0.98, v + 0.06), phase: phase * 0.8 + 2).fill(c.opacity(0.40))
            Liquid(level: v, phase: phase).fill(LinearGradient(colors: [c, c.opacity(0.70)], startPoint: .top, endPoint: .bottom))
            VStack(spacing: -4) { Text("\(Int((v * 100).rounded()))").font(.system(size: 54, weight: .bold)).monospacedDigit(); Text("RAM").font(.system(size: 18, weight: .heavy)) }
                .foregroundStyle(.white).shadow(color: .black.opacity(0.65), radius: 4, y: 2)
            Circle().trim(from: 0.55, to: 0.70).stroke(.white.opacity(0.55), style: StrokeStyle(lineWidth: 5, lineCap: .round)).padding(12)
        }
        .frame(width: 136, height: 136).clipShape(Circle()).overlay(Circle().strokeBorder(tone.ink.opacity(0.35), lineWidth: 4))
        .animation(.easeInOut(duration: 0.8), value: v)
    }
}

private func size(_ b: Double) -> String { b >= 1e12 ? String(format: "%.1f TB", b / 1e12) : b >= 1e10 ? "\(Int(b / 1e9)) GB" : String(format: "%.1f GB", b / 1e9) }

/// The memory stick itself, with its chips lit.
struct MemoryStick: View {
    @ObservedObject var stats: Stats; let tone: Tone
    var body: some View {
        let v = stats.memory, c = heat(v, tone, lit: true), all = Double(ProcessInfo.processInfo.physicalMemory) / 1.073741824
        VStack(spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("RAM").font(.system(size: 21, weight: .heavy)).foregroundStyle(tone.soft)
                Spacer(minLength: 0)
                Text(size(stats.sampled ? 9.1e9 : v * all)).font(.system(size: 19, weight: .bold)).foregroundStyle(tone.soft)
                Text("\(Int((v * 100).rounded()))%").font(.system(size: 34, weight: .bold)).monospacedDigit()
            }.lineLimit(1)
            VStack(spacing: 0) {
                HStack(spacing: 7) {
                    ForEach(0..<8, id: \.self) { i in
                        let full = max(0, min(1, v * 8 - Double(i)))
                        RoundedRectangle(cornerRadius: 4.5).fill(Color(white: 0.07))
                            .overlay { RoundedRectangle(cornerRadius: 4.5).fill(c).opacity(full).shadow(color: c.opacity(full * 0.8), radius: 6) }
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 10).frame(height: 62)
                .background(LinearGradient(colors: [Color(red: 0.10, green: 0.42, blue: 0.30), Color(red: 0.05, green: 0.27, blue: 0.20)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 8))
                Canvas { g, s in
                    let n = 40, dx = s.width / CGFloat(n)
                    for i in 0..<n where i != 16 { g.fill(Path(CGRect(x: dx * (CGFloat(i) + 0.18), y: 0, width: dx * 0.64, height: s.height)), with: .color(tone.light ? Color(red: 0.66, green: 0.46, blue: 0.10) : Color(red: 0.93, green: 0.76, blue: 0.36))) }
                }.frame(height: 12).padding(.horizontal, 8)
            }
        }.padding(.horizontal, 22)
    }
}

/// An open hard disk: the ring is what is used.
struct HardDisk: View {
    @ObservedObject var stats: Stats; let tone: Tone
    var body: some View {
        HStack(spacing: 18) {
            ZStack {
                Circle().stroke(tone.ink.opacity(0.14), lineWidth: 11).padding(6)
                Circle().trim(from: 0, to: stats.disk).stroke(heat(stats.disk, tone), style: StrokeStyle(lineWidth: 11, lineCap: .round)).rotationEffect(.degrees(-90)).padding(6)
                Circle().fill(AngularGradient(colors: [Color(white: 0.92), Color(white: 0.55), Color(white: 0.88), Color(white: 0.50), Color(white: 0.95), Color(white: 0.58), Color(white: 0.92)], center: .center)).padding(17)
                ForEach(0..<3, id: \.self) { i in Circle().strokeBorder(.black.opacity(0.10), lineWidth: 0.8).padding(25 + 8 * CGFloat(i)) }
                Circle().fill(Color(white: 0.25)).frame(width: 28); Circle().fill(Color(white: 0.75)).frame(width: 11)
                // the arm with the head
                Path { p in p.move(to: CGPoint(x: 122, y: 119)); p.addLine(to: CGPoint(x: 82, y: 50)) }.stroke(Color(white: 0.16), style: StrokeStyle(lineWidth: 7, lineCap: .round))
                Circle().fill(Color(white: 0.16)).frame(width: 21).position(x: 120, y: 117)
            }.frame(width: 138, height: 138)
            VStack(alignment: .leading, spacing: 0) {
                Text(size(stats.freeDisk)).font(.system(size: 36, weight: .bold)).tracking(-0.8).minimumScaleFactor(0.7)
                Text("free of \(size(stats.allDisk))").font(.system(size: 15, weight: .semibold)).foregroundStyle(tone.soft).minimumScaleFactor(0.8)
            }.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
        }.padding(.leading, 13).padding(.trailing, 14)
    }
}

/// CPU as the level meter of a mixing desk.
struct Meter: View {
    @ObservedObject var stats: Stats; let tone: Tone
    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: -4) {
                Text("CPU").font(.system(size: 24, weight: .heavy)).foregroundStyle(tone.accent)
                HStack(alignment: .firstTextBaseline, spacing: 0) { Text("\(Int((stats.cpu * 100).rounded()))").font(.system(size: 62, weight: .bold)).monospacedDigit().tracking(-2); Text("%").font(.system(size: 26, weight: .bold)).foregroundStyle(tone.soft) }
            }.lineLimit(1).fixedSize().frame(width: 112, alignment: .leading)
            Canvas { g, s in
                let cols = 14, rows = 9, list = Array(stats.history.suffix(cols)), dx = s.width / CGFloat(cols), dy = s.height / CGFloat(rows)
                for c in 0..<cols {
                    let n = max(1, Int((min(1, list[c]) * Double(rows)).rounded(.up)))
                    for r in 0..<rows {
                        let colour: Color = r >= 8 ? .red : r >= 6 ? .orange : tone.accent
                        g.fill(Path(roundedRect: CGRect(x: dx * (CGFloat(c) + 0.1), y: s.height - dy * CGFloat(r + 1) + dy * 0.14, width: dx * 0.8, height: dy * 0.72), cornerRadius: dy * 0.2),
                               with: .color(r < n ? colour.opacity(c == cols - 1 ? 1 : 0.75) : tone.ink.opacity(0.09)))
                    }
                }
            }.frame(height: 118)
        }.padding(.horizontal, 22)
    }
}

/// Down grows up from the middle line, up grows down from it.
struct Traffic: View {
    @ObservedObject var stats: Stats; let tone: Tone
    private func rate(_ b: Double) -> String { b >= 1e6 ? String(format: b >= 1e7 ? "%.0f MB/s" : "%.1f MB/s", b / 1e6) : "\(Int(b / 1000)) KB/s" }
    var body: some View {
        ZStack(alignment: .leading) {
            Canvas { g, s in
                let n = stats.downs.count, dx = s.width / CGFloat(n), mid = s.height / 2, top = max((stats.downs + stats.ups).max() ?? 1, 10_000)
                for i in 0..<n {
                    func bar(_ v: Double, _ up: Bool, _ c: Color) {
                        let tall = max(dx * 0.28, s.height * 0.42 * sqrt(min(1, v / top)))   // square root, so small traffic shows too
                        g.fill(Path(roundedRect: CGRect(x: dx * (CGFloat(i) + 0.2), y: up ? mid - tall - 2 : mid + 2, width: dx * 0.6, height: tall), cornerRadius: dx * 0.3), with: .color(c.opacity(0.25 + 0.65 * Double(i) / Double(n))))
                    }
                    bar(stats.downs[i], true, tone.accent); bar(stats.ups[i], false, tone.ink.opacity(0.75))
                }
            }.mask(LinearGradient(colors: [.black.opacity(0.07), .black], startPoint: UnitPoint(x: 0.58, y: 0), endPoint: UnitPoint(x: 0.78, y: 0)))
            VStack(alignment: .leading, spacing: 14) { line("arrow.down", stats.down, tone.accent); line("arrow.up", stats.up, tone.ink) }.padding(.leading, 22)
        }
    }
    private func line(_ symbol: String, _ v: Double, _ colour: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 19, weight: .heavy)).foregroundStyle(colour).frame(width: 40, height: 40).background(colour.opacity(0.18), in: Circle())
            Text(rate(v)).font(.system(size: 29, weight: .bold)).monospacedDigit().lineLimit(1).fixedSize()
        }
    }
}
