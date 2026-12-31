import AppKit
import NublooCore
import SwiftUI

/// The colours a face draws with, worked out from its look.
struct Tone {
    var ink: Color, accent: Color, onAccent: Color, light: Bool
    /// The accent at full brightness, for lights inside dark things.
    var lit: Color
    /// Glass, bare and night have no colour of their own to tint cards with.
    var neutral: Bool
    var faint: Color { ink.opacity(0.16) }
    var soft: Color { ink.opacity(light ? 0.66 : 0.74) }

    init(_ look: WidgetLook, scene: RGB, dark: RGB = [0.05, 0.09, 0.22]) {
        let p = look.style.palette
        light = p?.light ?? false; neutral = p == nil || look.style == .night
        // Automatic is the palette's own accent, or the wallpaper's colour where there is no palette.
        var c = look.colour.rgb ?? p?.accent ?? scene
        if light, look.colour != .auto {   // purer, and dark enough to read on a light surface
            c -= c.min() * 0.5
            c *= look.colour == .white ? 0.2 : min(1, 0.36 / (c.x * 0.3 + c.y * 0.55 + c.z * 0.15))
        }
        if look.style == .shade, look.colour == .auto { c = dark }
        ink = look.style == .shade ? Color(dark) : Color(p?.text ?? [1, 1, 1]); accent = Color(c); lit = Color(c / max(c.max(), 0.01))
        onAccent = light || look.style == .shade ? .white : Color(red: 0.05, green: 0.055, blue: 0.067)
    }
}

/// Everything the faces read.
@MainActor
struct Sources {
    var world: World, stats: Stats, agenda: Agenda
}

/// A widget: its surface, then its design in the chosen colours and typeface.
struct WidgetFace: View {
    let item: WidgetItem, from: Sources
    /// Glass is drawn by the wallpaper itself. Where there is no wallpaper under it, a plain stand-in is drawn here.
    var standIn = false
    /// The wallpaper it stands on, when that is not the main screen's.
    var stage: Stage?
    @ObservedObject var world: World

    init(item: WidgetItem, from: Sources, standIn: Bool = false, stage: Stage? = nil) { self.stage = stage; self.item = item; self.from = from; self.standIn = standIn; world = from.world }

    var body: some View {
        let dark = world.tint.first.map { RGB($0.x, $0.y, $0.z) * 0.42 } ?? RGB(0.05, 0.09, 0.22)
        let tone = Tone(item.look, scene: world.sceneColour, dark: dark), style = item.look.style, size = item.design.size.points
        let shape = RoundedRectangle(cornerRadius: item.design.corner, style: item.design == .dial ? .circular : .continuous)
        content(tone)
            .frame(width: size.width, height: size.height)
            .fontDesign(item.look.type.design)
            .foregroundStyle(tone.ink)
            .shadow(color: .black.opacity(style == .glass || style == .bare ? 0.30 : 0), radius: 5, y: 1)
            .background { surface(style, shape) }
            .clipShape(shape)
            .mask {
                if item.design.size == .wide, style == .bare || style == .shade, world.scene == .summit, !standIn { Summit(stage: stage ?? .desktop, at: CGPoint(x: item.x, y: item.y)) }
                else if item.design.size == .wide, style == .bare || style == .shade, world.scene == .picture, let l = world.skyline, !standIn { Horizon(stage: stage ?? .desktop, at: CGPoint(x: item.x, y: item.y), sky: l) }
                else { Rectangle() }
            }
            .overlay {
                if style.palette != nil {
                    shape.inset(by: 0.5).stroke(LinearGradient(colors: [.white.opacity(0.26), .white.opacity(0.06)], startPoint: .top, endPoint: .bottom), lineWidth: 1).allowsHitTesting(false)
                }
            }
            .contentShape(shape)
            .environment(\.colorScheme, tone.light ? .light : .dark)
            .accessibilityElement(children: .contain).accessibilityLabel("\(item.design.group.title): \(item.design.title)")
    }

    @ViewBuilder private func surface(_ style: WidgetStyle, _ shape: RoundedRectangle) -> some View {
        switch style {
        case .glass:
            ZStack {
                if standIn { shape.fill(.white.opacity(0.13)) }
                shape.inset(by: 0.5).stroke(LinearGradient(colors: [.white.opacity(0.42), .white.opacity(0.08), .white.opacity(0.20)],
                                                           startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            }
        case .bare, .shade: Color.white.opacity(0.004)   // nothing to see, but it can still be dragged
        default:
            if let p = style.palette {
                ZStack {
                    shape.fill(LinearGradient(colors: [Color(p.top), Color(p.bottom)], startPoint: .top, endPoint: .bottom))
                    // Light falls from the top left, and the bottom edge turns away from it.
                    shape.fill(RadialGradient(colors: [.white.opacity(p.light ? 0.50 : 0.15), .clear], center: .init(x: 0.12, y: -0.1), startRadius: 0, endRadius: 250))
                    shape.fill(LinearGradient(colors: [.clear, .black.opacity(p.light ? 0.07 : 0.22)], startPoint: .init(x: 0.5, y: 0.55), endPoint: .bottom))
                }
            }
        }
    }

    @ViewBuilder private func content(_ tone: Tone) -> some View {
        let world = from.world, stats = from.stats
        switch item.design {
        case .flip: FlipClock(world: world, tone: tone)
        case .led: LEDClock(world: world, tone: tone).padding(12)
        case .monthLeft: MonthLeft(world: world, tone: tone).padding(.horizontal, 20)
        case .sky: SkyWindow(world: world, tone: tone)
        case .cover: CoverPlayer(world: world, tone: tone)
        case .revs: RevCounter(stats: stats, tone: tone)
        case .memory: MemoryGlass(stats: stats, tone: tone)
        case .stick: MemoryStick(stats: stats, tone: tone)
        case .drive: HardDisk(stats: stats, tone: tone)
        case .dayArc: DayArc(world: world, tone: tone).padding(18)
        case .dial: Watch(world: world, tone: tone)
        case .stack: Rollers(world: world, tone: tone)
        case .neon: NeonClock(world: world, tone: tone)
        case .hourglass: Hourglass(world: world, tone: tone)
        case .cassette: Cassette(world: world, tone: tone)
        case .words: Words(world: world, tone: tone).padding(20)
        case .date: TearOff(world: world, tone: tone)
        case .month: MonthFace(world: world, tone: tone).padding(14)
        case .week: WeekFace(world: world, tone: tone).padding(.horizontal, 12)
        case .year: YearFace(world: world, tone: tone).padding(18)
        case .upNext: UpNext(world: world, agenda: from.agenda, tone: tone).padding(18)
        case .weatherNow: Thermometer(world: world, tone: tone)
        case .hours: HoursFace(world: world, tone: tone).padding(.vertical, 16)
        case .days: DaysFace(world: world, tone: tone).padding(16)
        case .moon: MoonFace(world: world, tone: tone)
        case .player: Player(world: world, tone: tone).padding(16)
        case .sleeve: Sleeve(world: world, tone: tone)
        case .vinyl: Turntable(world: world, tone: tone)
        case .playing: PlayingStrip(world: world, tone: tone).padding(12)
        case .charge: ChargeCell(stats: stats, tone: tone)
        case .cell: ChargeStrip(stats: stats, tone: tone)
        case .gauges: Dashboard(stats: stats, tone: tone)
        case .processor: Meter(stats: stats, tone: tone)
        case .network: Traffic(stats: stats, tone: tone)
        case .tall: BigClock(world: world, tone: tone, heavy: false)
        case .frost: BigClock(world: world, tone: tone, heavy: true)
        case .planner: Planner(world: world, agenda: from.agenda, tone: tone).padding(18)
        case .reminders: TaskList(world: world, agenda: from.agenda, tone: tone).padding(18)
        case .note: PaperNote(text: item.text, tone: tone)
        case .photo, .photoWide: PhotoFace(file: item.picture, tone: tone, wide: item.design == .photoWide)
        case .sunrise: SunriseFace(world: world, tone: tone).padding(15)
        }
    }
}

// MARK: - Parts

func degrees(_ c: Double) -> String {
    let s = Measurement(value: c, unit: UnitTemperature.celsius)
        .formatted(.measurement(width: .narrow, usage: .weather, hidesScaleName: true, numberFormatStyle: .number.precision(.fractionLength(0))))
    return s == "-0°" ? "0°" : s   // a little below zero rounds to nothing
}
private func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }

/// The Mac's own 12 or 24 hour time: the digits, and AM or PM if it is used.
func clock(_ date: Date) -> (digits: String, mark: String?) {
    let f = DateFormatter(); f.timeStyle = .short
    let all = f.string(from: date), mark = Calendar.current.component(.hour, from: date) < 12 ? f.amSymbol! : f.pmSymbol!
    return all.contains(mark) ? (all.replacingOccurrences(of: mark, with: "").trimmingCharacters(in: .whitespaces), mark) : (all, nil)
}

struct EmptyNote: View {
    var symbol: String, title: String, line: String, tone: Tone
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Image(systemName: symbol).font(.system(size: 20)).foregroundStyle(tone.accent)
            Spacer(minLength: 0)
            Text(title).font(.system(size: 13, weight: .bold))
            Text(line).font(.system(size: 11.5)).foregroundStyle(tone.soft).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - Time

private struct DayArc: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        TimelineView(.everyMinute) { line in
            let now = world.now(line.date), t = clock(now)
            VStack(alignment: .leading, spacing: 0) {
                Text(now, format: .dateTime.weekday(.wide).day().month(.wide)).font(.system(size: 14, weight: .bold)).foregroundStyle(tone.soft)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(t.digits).font(.system(size: 62, weight: .bold)).tracking(-2).monospacedDigit()
                    if let m = t.mark { Text(m).font(.system(size: 18, weight: .semibold)) }
                }.lineLimit(1).minimumScaleFactor(0.5).frame(height: 70)
                Spacer(minLength: 2)
                SunLine(world: world, now: now, tone: tone).frame(height: 24)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Today's path of the sun from midnight to midnight, with the horizon and where the sun is now.
struct SunLine: View {
    @ObservedObject var world: World; let now: Date, tone: Tone
    var body: some View {
        Canvas { ctx, size in
            let day = Calendar.current.startOfDay(for: now), n = 72
            let heights = (0...n).map { world.sun(at: day.addingTimeInterval(Double($0) / Double(n) * 86400)).elevation }
            let top = heights.max() ?? 1, bottom = heights.min() ?? -1
            func point(_ f: Double, _ e: Double) -> CGPoint { CGPoint(x: 4 + f * (size.width - 8), y: 4 + (top - e) / max(top - bottom, 1) * (size.height - 8)) }
            var path = Path()
            for (i, e) in heights.enumerated() { let p = point(Double(i) / Double(n), e); if i == 0 { path.move(to: p) } else { path.addLine(to: p) } }
            let level = min(max(point(0, 0).y, 0), size.height)
            var above = ctx; above.clip(to: Path(CGRect(x: 0, y: 0, width: size.width, height: level)))
            above.stroke(path, with: .color(tone.accent), lineWidth: 2)
            var below = ctx; below.clip(to: Path(CGRect(x: 0, y: level, width: size.width, height: size.height - level)))
            below.stroke(path, with: .color(tone.ink.opacity(0.3)), lineWidth: 1.5)
            ctx.fill(Path(CGRect(x: 0, y: level, width: size.width, height: 0.5)), with: .color(tone.ink.opacity(0.35)))
            let p = point(now.timeIntervalSince(day) / 86400, world.sun(at: now).elevation)
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - 4.5, y: p.y - 4.5, width: 9, height: 9)), with: .color(tone.ink))
        }.accessibilityHidden(true)
    }
}

private struct Words: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        TimelineView(.everyMinute) { line in
            let now = world.now(line.date), c = Calendar.current.dateComponents([.hour, .minute], from: now)
            VStack(alignment: .leading, spacing: 6) {
                Spacer(minLength: 0)
                let said = TimeWords.say(hour: c.hour!, minute: c.minute!), words = said.split(separator: " ").map(String.init), last = words.last ?? "", first = words.dropLast().joined(separator: " ")
                VStack(alignment: .leading, spacing: -9) {
                    if !first.isEmpty { Text(first.prefix(1).uppercased() + first.dropFirst()).font(.system(size: 31, weight: .light)).tracking(-0.4) }
                    Text(first.isEmpty ? last.prefix(1).uppercased() + last.dropFirst() : last).font(.system(size: 58, weight: .heavy)).tracking(-2.2)
                }.lineLimit(1).minimumScaleFactor(0.5)
                Text(now, format: .dateTime.weekday(.wide).day().month(.wide)).font(.system(size: 14, weight: .semibold)).foregroundStyle(tone.accent)
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
    }
}

// MARK: - Calendar

struct MonthFace: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        TimelineView(.everyMinute) { line in
            let c = Calendar.current, now = world.now(line.date), today = c.component(.day, from: now)
            let first = c.date(from: c.dateComponents([.year, .month], from: now))!, count = c.range(of: .day, in: .month, for: now)!.count
            let lead = (c.component(.weekday, from: first) - c.firstWeekday + 7) % 7, rows = (lead + count + 6) / 7
            VStack(alignment: .leading, spacing: 0) {
                Text(now, format: .dateTime.month(.wide)).font(.system(size: 13, weight: .bold)).foregroundStyle(tone.accent).padding(.leading, 3).padding(.bottom, 3)
                ForEach(-1..<rows, id: \.self) { r in
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { d in
                            let n = r * 7 + d - lead + 1
                            Group {
                                if r < 0 { Text(c.veryShortStandaloneWeekdaySymbols[(d + c.firstWeekday - 1) % 7]).foregroundStyle(tone.ink.opacity(0.5)) }
                                else if n >= 1, n <= count {
                                    Text("\(n)").foregroundStyle(n == today ? tone.onAccent : n < today ? tone.ink.opacity(0.45) : tone.ink)
                                        .background { if n == today { Circle().fill(tone.accent).frame(width: 18, height: 18) } }
                                } else { Text(" ") }
                            }
                            .font(.system(size: 10, weight: n == today && r >= 0 ? .bold : .medium)).monospacedDigit().frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
            }
        }
    }
}

private struct WeekFace: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        TimelineView(.everyMinute) { line in
            let c = Calendar.current, now = world.now(line.date), start = c.dateInterval(of: .weekOfYear, for: now)!.start
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    let d = c.date(byAdding: .day, value: i, to: start)!, today = c.isDate(d, inSameDayAs: now)
                    VStack(spacing: 2) {
                        Text(d, format: .dateTime.weekday(.abbreviated)).font(.system(size: 10.5, weight: .bold)).opacity(today ? 0.8 : 0.6)
                        Text("\(c.component(.day, from: d))").font(.system(size: 20, weight: today ? .bold : .medium)).monospacedDigit().opacity(d < now && !today ? 0.5 : 1)
                    }
                    .foregroundStyle(today ? tone.onAccent : tone.ink)
                    .frame(maxWidth: .infinity).frame(height: 54)
                    .background { if today { RoundedRectangle(cornerRadius: 15, style: .continuous).fill(tone.accent) } }
                }
            }.frame(maxHeight: .infinity)
        }
    }
}

/// A row a month and a dot a day, so the year fills up from the top.
private struct YearFace: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        TimelineView(.everyMinute) { line in
            let c = Calendar.current, now = world.now(line.date), year = c.component(.year, from: now)
            let day = c.ordinality(of: .day, in: .year, for: now)!, all = c.range(of: .day, in: .year, for: now)!.count
            let here = (c.component(.month, from: now), c.component(.day, from: now))
            let months = (1...12).map { c.range(of: .day, in: .month, for: c.date(from: DateComponents(year: year, month: $0))!)!.count }
            VStack(spacing: 9) {
                HStack(alignment: .firstTextBaseline) {
                    Text(String(year)).font(.system(size: 15, weight: .bold))
                    Spacer()
                    Text(all == day ? "Last day" : all - day == 1 ? "1 day left" : "\(all - day) days left").font(.system(size: 12, weight: .semibold)).foregroundStyle(tone.accent)
                }
                Canvas { ctx, size in
                    let w = size.width / 31, h = size.height / 12
                    for (m, days) in months.enumerated() {
                        for d in 1...days {
                            let today = (m + 1, d) == here, past = (m + 1, d) < here, r = today ? 3.8 : 2.5
                            let p = CGPoint(x: (Double(d) - 0.5) * w, y: (Double(m) + 0.5) * h)
                            ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)),
                                     with: .color(today ? tone.accent : tone.ink.opacity(past ? 0.85 : 0.22)))
                        }
                    }
                }
            }
        }
    }
}

private struct UpNext: View {
    @ObservedObject var world: World; @ObservedObject var agenda: Agenda; let tone: Tone
    private func when(_ e: Agenda.Event) -> String {
        let c = Calendar.current, now = world.now()
        let day = c.isDate(e.start, inSameDayAs: now) || e.start < now ? "" : c.isDate(e.start, inSameDayAs: now.addingTimeInterval(86400)) ? "Tomorrow" : e.start.formatted(.dateTime.weekday(.abbreviated))
        return ([day, e.allDay ? "All day" : e.start.formatted(date: .omitted, time: .shortened)].filter { !$0.isEmpty }).joined(separator: ", ")
    }
    var body: some View {
        if !agenda.allowed {
            Button { agenda.ask() } label: {
                EmptyNote(symbol: "calendar", title: "Show your next events", line: "Click to allow your calendar. Events stay on this Mac.", tone: tone).contentShape(Rectangle())
            }.buttonStyle(.plain)
        } else if agenda.events.isEmpty {
            EmptyNote(symbol: "calendar", title: "Nothing coming up", line: "The next seven days are free.", tone: tone)
        } else {
            VStack(alignment: .leading, spacing: 9) {
                Text("Up next").font(.system(size: 13, weight: .bold)).foregroundStyle(tone.accent)
                ForEach(agenda.events) { e in
                    HStack(spacing: 9) {
                        Capsule().fill(e.colour).frame(width: 4, height: 24)
                        Text(e.title).font(.system(size: 14, weight: .bold)).lineLimit(1)
                        Spacer(minLength: 6)
                        Text(when(e)).font(.system(size: 12)).foregroundStyle(tone.soft).monospacedDigit().lineLimit(1).fixedSize()
                    }
                }
                Spacer(minLength: 0)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Weather

struct WeatherMissing: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        EmptyNote(symbol: "cloud", title: world.place == nil ? "No place found" : "Waiting for the weather",
                  line: world.place == nil ? "Your time zone has no city to use." : "It comes when you are online.", tone: tone)
    }
}

/// The next hours as one line that rises and falls with the temperature.
private struct HoursFace: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        if let w = world.weather, w.hours.count >= 6 {
            let all = Array(w.hours.prefix(12)), low = all.map(\.temperature).min()!, high = max(all.map(\.temperature).max()!, low + 3)
            GeometryReader { g in
                let step = g.size.width / CGFloat(all.count), top = 24.0, tall = 38.0
                let y = { (t: Double) in top + 12 + (1 - (t - low) / (high - low)) * tall }
                let points = all.enumerated().map { CGPoint(x: (CGFloat($0) + 0.5) * step, y: y($1.temperature)) }
                ZStack(alignment: .topLeading) {
                    curve([CGPoint(x: 0, y: points[0].y)] + points + [CGPoint(x: g.size.width, y: points.last!.y)], closed: g.size.height)
                        .fill(LinearGradient(colors: [tone.accent.opacity(0.38), tone.accent.opacity(0)], startPoint: .init(x: 0, y: 0.2), endPoint: .init(x: 0, y: 0.8)))
                    curve([CGPoint(x: 0, y: points[0].y)] + points + [CGPoint(x: g.size.width, y: points.last!.y)], closed: nil).stroke(tone.accent, lineWidth: 2.5)
                    ForEach(Array(stride(from: 0, to: all.count, by: 2)), id: \.self) { i in
                        let h = all[i]
                        Text(degrees(h.temperature)).font(.system(size: 14, weight: .bold)).position(x: points[i].x + step / 2, y: min(points[i].y, points[min(i + 1, all.count - 1)].y) - 13)
                        Image(systemName: Weather.symbol(h.code, night: world.night(at: h.date))).symbolRenderingMode(.multicolor).font(.system(size: 16)).position(x: points[i].x + step / 2, y: g.size.height - 28)
                        Text(i == 0 ? "Now" : h.date.formatted(.dateTime.hour(.defaultDigits(amPM: .narrow)))).font(.system(size: 11, weight: .semibold)).foregroundStyle(tone.soft)
                            .position(x: points[i].x + step / 2, y: g.size.height - 7)
                    }
                }
            }
        } else { WeatherMissing(world: world, tone: tone).padding(.horizontal, 18) }
    }
    private func curve(_ p: [CGPoint], closed bottom: CGFloat?) -> Path {
        Path { path in
            path.move(to: p[0])
            for i in 1..<p.count {
                let mid = (p[i - 1].x + p[i].x) / 2
                path.addCurve(to: p[i], control1: CGPoint(x: mid, y: p[i - 1].y), control2: CGPoint(x: mid, y: p[i].y))
            }
            if let bottom { path.addLine(to: CGPoint(x: p.last!.x, y: bottom)); path.addLine(to: CGPoint(x: p[0].x, y: bottom)); path.closeSubpath() }
        }
    }
}

private struct DaysFace: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        if let w = world.weather, let low = w.days.map(\.low).min(), let high = w.days.map(\.high).max() {
            let span = max(high - low, 1), tall = 44.0
            HStack(spacing: 0) {
                ForEach(Array(w.days.prefix(6).enumerated()), id: \.offset) { i, d in
                    VStack(spacing: 3) {
                        Text(i == 0 ? "Today" : d.date.formatted(.dateTime.weekday(.abbreviated))).font(.system(size: 11, weight: .bold)).foregroundStyle(i == 0 ? tone.accent : tone.soft)
                        Image(systemName: Weather.symbol(d.code, night: false)).symbolRenderingMode(.multicolor).font(.system(size: 16)).frame(height: 18)
                        Text(degrees(d.high)).font(.system(size: 12.5, weight: .bold))
                        ZStack(alignment: .top) {
                            Capsule().fill(tone.faint).frame(width: 6, height: tall)
                            Capsule().fill(tone.accent).frame(width: 6, height: max(6, (d.high - d.low) / span * tall)).offset(y: (high - d.high) / span * tall)
                        }.frame(height: tall, alignment: .top)
                        Text(degrees(d.low)).font(.system(size: 12)).foregroundStyle(tone.soft)
                    }.frame(maxWidth: .infinity)
                }
            }
        } else { WeatherMissing(world: world, tone: tone) }
    }
}

/// Tonight's moon with its real phase.
private struct MoonFace: View {
    @ObservedObject var world: World; let tone: Tone
    private static let seas: [(Double, Double, Double)] = [(-0.35, -0.38, 0.24), (0.10, -0.42, 0.17), (0.34, -0.20, 0.19), (-0.48, 0.05, 0.22), (0.45, 0.10, 0.12), (-0.20, 0.42, 0.13), (0.10, 0.02, 0.10)]
    var body: some View {
        TimelineView(.everyMinute) { line in
            let phase = world.fixed == nil ? Moon.phase(line.date) : 0.36
            VStack(spacing: 8) {
                Canvas { ctx, size in
                    let r = size.width / 2, k = cos(phase * 2 * .pi), waxing = phase < 0.5
                    let disc = Path(ellipseIn: CGRect(origin: .zero, size: size))
                    ctx.fill(disc, with: .color(tone.light ? Color(white: 0.80) : Color(red: 0.13, green: 0.14, blue: 0.19)))
                    var lit = Path()
                    let n = 60
                    for i in 0...n { let y = -1 + 2 * Double(i) / Double(n), s = sqrt(max(0, 1 - y * y)); let p = CGPoint(x: r + (waxing ? s : -s) * r, y: r + y * r); if i == 0 { lit.move(to: p) } else { lit.addLine(to: p) } }
                    for i in (0...n).reversed() { let y = -1 + 2 * Double(i) / Double(n), s = sqrt(max(0, 1 - y * y)); lit.addLine(to: CGPoint(x: r + (waxing ? k * s : -k * s) * r, y: r + y * r)) }
                    lit.closeSubpath()
                    ctx.clip(to: disc)
                    ctx.drawLayer { l in
                        l.addFilter(.blur(radius: 1.2)); l.clip(to: disc)
                        l.fill(lit, with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.99, blue: 0.95), Color(red: 0.84, green: 0.83, blue: 0.80)]), center: CGPoint(x: r * 0.9, y: r * 0.8), startRadius: 0, endRadius: r * 1.4))
                    }
                    ctx.drawLayer { l in
                        l.addFilter(.blur(radius: 2.5)); l.clip(to: lit)
                        for (x, y, q) in Self.seas { l.fill(Path(ellipseIn: CGRect(x: r + (x - q) * r, y: r + (y - q) * r, width: 2 * q * r, height: 1.8 * q * r)), with: .color(Color(red: 0.55, green: 0.55, blue: 0.58).opacity(0.38))) }
                    }
                }.frame(width: 94, height: 94)
                Text(Moon.name(phase)).font(.system(size: 13, weight: .bold)).foregroundStyle(tone.accent)
            }
        }
    }
}

// MARK: - Music

struct Artwork: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        if let c = world.cover { Image(nsImage: c).resizable().aspectRatio(contentMode: .fill) } else {
            ZStack {
                LinearGradient(colors: [tone.accent.opacity(0.75), tone.accent.opacity(0.35)], startPoint: .top, endPoint: .bottom)
                Image(systemName: "music.note").font(.system(size: 22, weight: .semibold)).foregroundStyle(.white)
            }
        }
    }
}

struct NoMusic: View {
    let tone: Tone
    var body: some View { EmptyNote(symbol: "music.note", title: "Nothing playing", line: "Start a song in any app", tone: tone) }
}

private struct Player: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        if let t = world.track {
            VStack(alignment: .leading, spacing: 0) {
                Artwork(world: world, tone: tone).frame(width: 54, height: 54).clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                Spacer(minLength: 4)
                Text(t.title).font(.system(size: 13, weight: .bold)).lineLimit(1)
                Text(t.artist.isEmpty ? t.name : t.artist).font(.system(size: 11.5)).foregroundStyle(tone.soft).lineLimit(1)
                RoundControls(world: world, tone: tone, size: 32).frame(maxWidth: .infinity).padding(.top, 6)
            }.frame(maxWidth: .infinity, alignment: .leading)
        } else { NoMusic(tone: tone) }
    }
}

/// The cover, edge to edge.
private struct Sleeve: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        if let t = world.track {
            ZStack(alignment: .bottomLeading) {
                Artwork(world: world, tone: tone).frame(width: 164, height: 164).clipped()
                LinearGradient(colors: [.clear, .black.opacity(0.72)], startPoint: .init(x: 0, y: 0.35), endPoint: .bottom)
                HStack(alignment: .bottom, spacing: 4) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(t.title).font(.system(size: 14, weight: .bold)).lineLimit(2)
                        Text(t.artist.isEmpty ? t.name : t.artist).font(.system(size: 11.5, weight: .semibold)).opacity(0.85).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Button { world.stream.send("toggle") } label: { Image(systemName: t.playing ? "pause.fill" : "play.fill").font(.system(size: 17)).frame(width: 26, height: 26).contentShape(Rectangle()) }
                        .buttonStyle(.plain).accessibilityLabel(t.playing ? "Pause" : "Play")
                }.padding(14).foregroundStyle(.white)
            }
        } else { NoMusic(tone: tone).padding(18) }
    }
}

enum Record {
    static func picture(_ cover: NSImage?) -> NSImage {
        NSImage(size: CGSize(width: 280, height: 280), flipped: false) { r in
            NSColor(white: 0.035, alpha: 1).setFill(); NSBezierPath(ovalIn: r).fill()
            for i in stride(from: 6.0, to: 88, by: 2.6) {
                NSColor(white: 1, alpha: Int(i / 2.6) % 9 == 0 ? 0.02 : 0.075).setStroke()
                let p = NSBezierPath(ovalIn: r.insetBy(dx: i, dy: i)); p.lineWidth = 0.9; p.stroke()
            }
            // Two soft reflections across the grooves.
            NSGraphicsContext.saveGraphicsState()
            let ring = NSBezierPath(ovalIn: r.insetBy(dx: 5, dy: 5)); ring.append(NSBezierPath(ovalIn: r.insetBy(dx: 88, dy: 88)).reversed); ring.addClip()
            for a in [40.0, 220.0] {
                for (spread, alpha) in [(17.0, 0.05), (11.0, 0.06), (5.0, 0.07)] {
                    let w = NSBezierPath(); w.move(to: CGPoint(x: 140, y: 140)); w.appendArc(withCenter: CGPoint(x: 140, y: 140), radius: 140, startAngle: a - spread, endAngle: a + spread); w.close()
                    NSColor(white: 1, alpha: alpha).setFill(); w.fill()
                }
            }
            NSGraphicsContext.restoreGraphicsState()
            let label = r.insetBy(dx: 88, dy: 88)
            NSGraphicsContext.saveGraphicsState(); NSBezierPath(ovalIn: label).addClip()
            if let cover { cover.draw(in: label) } else { NSColor(red: 0.85, green: 0.35, blue: 0.25, alpha: 1).setFill(); label.fill() }
            NSGraphicsContext.restoreGraphicsState()
            NSColor(white: 0.03, alpha: 1).setFill(); NSBezierPath(ovalIn: CGRect(x: 134, y: 134, width: 12, height: 12)).fill()
            return true
        }
    }
}

/// Turned by the window server, so it costs this app nothing while it moves.
struct Turning: NSViewRepresentable {
    let cover: NSImage?, playing: Bool
    /// Turned instead of a record.
    var still: NSImage? = nil
    final class Disc: NSView {
        let disc = CALayer(); weak var shown: NSImage?; var drawn = false
        override init(frame: NSRect) { super.init(frame: frame); wantsLayer = true; layer?.addSublayer(disc); disc.speed = 0 }
        required init?(coder: NSCoder) { fatalError() }
        override var mouseDownCanMoveWindow: Bool { true }
        override func layout() {
            super.layout(); CATransaction.begin(); CATransaction.setDisableActions(true)
            disc.bounds = bounds; disc.position = CGPoint(x: bounds.midX, y: bounds.midY); CATransaction.commit()
        }
        override func viewDidMoveToWindow() {
            guard window != nil, disc.animation(forKey: "turn") == nil else { return }
            let a = CABasicAnimation(keyPath: "transform.rotation.z"); a.fromValue = 0; a.toValue = -2 * Double.pi; a.duration = 6; a.repeatCount = .infinity
            a.isRemovedOnCompletion = false; disc.add(a, forKey: "turn")
        }
        func play(_ on: Bool) {
            let on = on && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            if on, disc.speed == 0 {
                let was = disc.timeOffset; disc.speed = 1; disc.timeOffset = 0; disc.beginTime = 0
                disc.beginTime = disc.convertTime(CACurrentMediaTime(), from: nil) - was
            } else if !on, disc.speed != 0 { let t = disc.convertTime(CACurrentMediaTime(), from: nil); disc.speed = 0; disc.timeOffset = t }
        }
    }
    func makeNSView(context: Context) -> Disc { Disc() }
    func updateNSView(_ v: Disc, context: Context) {
        if !v.drawn || v.shown !== cover { v.disc.contents = still ?? Record.picture(cover); v.shown = cover; v.drawn = true }
        v.play(playing)
    }
}

private struct PlayingStrip: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        if let t = world.track {
            HStack(spacing: 12) {
                Artwork(world: world, tone: tone).frame(width: 50, height: 50).clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(t.title).font(.system(size: 14, weight: .bold)).lineLimit(1)
                    Text(t.artist.isEmpty ? t.name : t.artist).font(.system(size: 11.5)).foregroundStyle(tone.soft).lineLimit(1)
                    TimelineView(.animation(minimumInterval: 1, paused: !t.playing)) { line in
                        let f = t.duration > 0 ? (world.fixed == nil ? t.position(at: line.date) : 82) / t.duration : 0
                        GeometryReader { g in
                            Capsule().fill(tone.faint).overlay(alignment: .leading) { Capsule().fill(tone.accent).frame(width: max(5, g.size.width * min(1, f))) }
                        }.frame(height: 5)
                    }.padding(.top, 5)
                }
                RoundControls(world: world, tone: tone, size: 34)
            }
        } else {
            HStack(spacing: 12) {
                Image(systemName: "music.note").font(.system(size: 20)).foregroundStyle(tone.accent).frame(width: 50, height: 50)
                Text("Nothing playing").font(.system(size: 14, weight: .bold)); Spacer()
            }
        }
    }
}

// MARK: - Battery

func timeLeft(_ b: Stats.Battery) -> String {
    if b.charging { return b.minutes.map { "\($0 / 60)h \($0 % 60)m to full" } ?? "Charging" }
    if b.plugged { return "Plugged in" }
    return b.minutes.map { "\($0 / 60)h \($0 % 60)m left" } ?? "On battery"
}

