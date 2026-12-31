import AppKit
import NublooCore
import SwiftUI

// MARK: - Cassette

/// A tape of the song that is playing. The tape winds from the left reel to the right one as the song goes on.
struct Cassette: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        let t = world.track, playing = t?.playing == true
        TimelineView(.animation(minimumInterval: 5, paused: !playing)) { line in
                let at = t.map { $0.duration > 0 ? min(1, (world.fixed == nil ? $0.position(at: line.date) : 82) / $0.duration) : 0 } ?? 0
                ZStack {
                    ForEach(0..<4, id: \.self) { i in Screw().position(x: i % 2 == 0 ? 13 : 331, y: i < 2 ? 13 : 151) }
                    VStack(spacing: 7) {
                        label(t?.title ?? "Nothing playing", t.map { $0.artist.isEmpty ? $0.name : $0.artist } ?? "Side A", playing, at)
                        // Nothing to control without a song, so a line says how to start.
                        if t != nil { RoundControls(world: world, tone: tone, size: 28) } else { Text("Start a song in any app").font(.system(size: 12, weight: .semibold)).foregroundStyle(tone.soft).frame(height: 28) }
                    }.padding(.top, 13).padding(.bottom, 9)
                }
            }
    }

    private func label(_ title: String, _ artist: String, _ playing: Bool, _ at: Double) -> some View {
        let paper = Color(red: 0.965, green: 0.945, blue: 0.900), ink = Color(red: 0.13, green: 0.11, blue: 0.10)
        return VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title).font(.custom("Noteworthy-Bold", size: 17)).fontDesign(nil).lineLimit(1)
                Spacer(minLength: 0)
                Text(artist).font(.custom("Noteworthy-Light", size: 13)).fontDesign(nil).lineLimit(1).opacity(0.75)
            }.foregroundStyle(ink).padding(.horizontal, 14).frame(height: 31).overlay(alignment: .bottom) { Rectangle().fill(ink.opacity(0.18)).frame(height: 1).padding(.horizontal, 12) }
            ZStack {
                VStack(spacing: 0) { tone.accent; tone.accent.opacity(0.72); tone.accent.opacity(0.44) }
                HStack(spacing: 42) { Reel(world: world, playing: playing, tape: 1 - at); Reel(world: world, playing: playing, tape: at) }
                    .frame(width: 178, height: 48).background(Color(white: 0.07)).clipShape(Capsule())
                    .overlay { Capsule().strokeBorder(.black.opacity(0.35), lineWidth: 2) }
                    .overlay { Capsule().fill(LinearGradient(colors: [.white.opacity(0.22), .clear], startPoint: .top, endPoint: .center)).padding(3) }
            }.frame(height: 66)
        }
        .background(paper).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous)).shadow(color: .black.opacity(0.25), radius: 2, y: 1)
        .padding(.horizontal, 26).allowsHitTesting(false)
    }

    private struct Screw: View {
        var body: some View {
            ZStack { Circle().fill(LinearGradient(colors: [Color(white: 0.86), Color(white: 0.48)], startPoint: .top, endPoint: .bottom)); Capsule().fill(.black.opacity(0.55)).frame(width: 6, height: 1.4).rotationEffect(.degrees(35)) }
                .frame(width: 9, height: 9).allowsHitTesting(false)
        }
    }

    private struct Reel: View {
        @ObservedObject var world: World; let playing: Bool, tape: Double
        /// A white hub with six teeth.
        private static let hub = NSImage(size: CGSize(width: 96, height: 96), flipped: false) { r in
            NSColor(white: 0.94, alpha: 1).setFill()
            let ring = NSBezierPath(ovalIn: r.insetBy(dx: 2, dy: 2)); ring.append(NSBezierPath(ovalIn: r.insetBy(dx: 19, dy: 19)).reversed); ring.fill()
            for i in 0..<6 {
                let p = NSBezierPath(roundedRect: CGRect(x: -5, y: 17, width: 10, height: 15), xRadius: 3, yRadius: 3), m = NSAffineTransform()
                m.translateX(by: 48, yBy: 48); m.rotate(byDegrees: Double(i) * 60); p.transform(using: m as AffineTransform); p.fill()
            }
            return true
        }
        var body: some View {
            ZStack {
                let wide = 34 + 46 * tape.squareRoot()
                Circle().fill(RadialGradient(colors: [Color(red: 0.36, green: 0.22, blue: 0.15), Color(red: 0.20, green: 0.12, blue: 0.09)], center: .center, startRadius: 14, endRadius: 40)).frame(width: wide, height: wide)
                Group { if world.fixed != nil { Image(nsImage: Self.hub).resizable() } else { Turning(cover: nil, playing: playing, still: Self.hub) } }.frame(width: 30, height: 30)
            }.frame(width: 48, height: 48)
        }
    }
}

// MARK: - Neon

/// The time in bent glass tubes on a dark wall, which takes up the light.
struct NeonClock: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        TimelineView(.everyMinute) { line in
            let now = world.now(line.date), t = clock(now)
            ZStack {
                LinearGradient(colors: [Color(red: 0.085, green: 0.075, blue: 0.11), Color(red: 0.035, green: 0.03, blue: 0.05)], startPoint: .top, endPoint: .bottom)
                Canvas { ctx, size in   // wooden slats behind the tubes
                    for x in stride(from: 0.0, to: size.width, by: 21.5) {
                        ctx.fill(Path(CGRect(x: x, y: 0, width: 1.5, height: size.height)), with: .color(.black.opacity(0.55)))
                        ctx.fill(Path(CGRect(x: x + 1.5, y: 0, width: 1, height: size.height)), with: .color(.white.opacity(0.045)))
                    }
                }
                Ellipse().fill(tone.lit.opacity(0.42)).frame(width: 270, height: 96).blur(radius: 34)
                VStack(spacing: 0) {
                    tube(Text(t.digits).font(.system(size: 88, weight: .light, design: .rounded)).tracking(1), tone.lit)
                    tube(Text(now.formatted(.dateTime.weekday(.wide)).lowercased()).font(.custom("SnellRoundhand-Bold", size: 25)).fontDesign(nil), .white)
                }.lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 20)
            }
        }
    }
    private func tube(_ text: Text, _ c: Color) -> some View {
        ZStack {
            text.foregroundStyle(tone.lit).blur(radius: 13).opacity(0.95)
            text.foregroundStyle(c).blur(radius: 4)
            text.foregroundStyle(c)
            text.foregroundStyle(.white.opacity(0.72)).blur(radius: 0.6)
        }
        .shadow(color: .black.opacity(0.5), radius: 2, x: 2, y: 5)
        .accessibilityElement(children: .ignore).accessibilityLabel(text)
    }
}

// MARK: - Hourglass

/// Sand for the day: the top runs out at midnight.
struct Hourglass: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        TimelineView(.everyMinute) { line in
            let now = world.now(line.date), day = Calendar.current.dateInterval(of: .day, for: now)!, gone = now.timeIntervalSince(day.start) / day.duration, left = Int(day.end.timeIntervalSince(now) / 60)
            VStack(spacing: 12) {
                ZStack {
                    Glass().fill(tone.ink.opacity(0.09))
                    sand(gone).clipShape(Glass())
                    Glass().stroke(LinearGradient(colors: [.white.opacity(0.85), tone.ink.opacity(0.35)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.6)
                    Capsule().fill(.white.opacity(0.42)).frame(width: 3.5, height: 21).rotationEffect(.degrees(8)).offset(x: -21, y: -26)
                    ForEach([-1.0, 1], id: \.self) { s in
                        Capsule().fill(LinearGradient(colors: [Color(red: 0.72, green: 0.48, blue: 0.28), Color(red: 0.40, green: 0.23, blue: 0.12)], startPoint: .top, endPoint: .bottom)).frame(width: 78, height: 8).shadow(color: .black.opacity(0.3), radius: 2, y: 1).offset(y: s * 47)
                    }
                }.frame(width: 64, height: 94)
                Text(left >= 60 ? "\(left / 60)h \(left % 60)m left" : "\(left)m left").font(.system(size: 14, weight: .bold)).monospacedDigit()
            }.padding(.top, 5).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func sand(_ gone: Double) -> some View {
        Canvas { ctx, s in
            let mid = s.height / 2, c = s.width / 2, fill = GraphicsContext.Shading.linearGradient(Gradient(colors: [tone.accent.opacity(0.78), tone.accent]), startPoint: .zero, endPoint: CGPoint(x: s.width, y: s.height))
            let top = 9 + (mid - 13) * gone, dip = 5 * (1 - gone)
            var a = Path(); a.move(to: CGPoint(x: 0, y: top)); a.addQuadCurve(to: CGPoint(x: s.width, y: top), control: CGPoint(x: c, y: top + dip * 2)); a.addLine(to: CGPoint(x: s.width, y: mid)); a.addLine(to: CGPoint(x: 0, y: mid)); a.closeSubpath()
            ctx.fill(a, with: fill)
            let low = s.height - 5 - (mid - 14) * gone, heap = 4 + 6 * min(1, gone * 3)
            var b = Path(); b.move(to: CGPoint(x: 0, y: low + heap)); b.addQuadCurve(to: CGPoint(x: s.width, y: low + heap), control: CGPoint(x: c, y: low - heap)); b.addLine(to: CGPoint(x: s.width, y: s.height)); b.addLine(to: CGPoint(x: 0, y: s.height)); b.closeSubpath()
            ctx.fill(b, with: fill)
            ctx.fill(Path(CGRect(x: c - 0.9, y: mid - 3, width: 1.8, height: max(0, low - mid + 4))), with: .color(tone.accent))
        }
    }

    private struct Glass: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path(); let c = r.midX, m = r.midY, n = 3.5
            p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addCurve(to: CGPoint(x: c + n, y: m), control1: CGPoint(x: r.maxX, y: m * 0.72), control2: CGPoint(x: c + n, y: m * 0.78))
            p.addCurve(to: CGPoint(x: r.maxX, y: r.maxY), control1: CGPoint(x: c + n, y: m * 1.22), control2: CGPoint(x: r.maxX, y: m * 1.28))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.addCurve(to: CGPoint(x: c - n, y: m), control1: CGPoint(x: r.minX, y: m * 1.28), control2: CGPoint(x: c - n, y: m * 1.22))
            p.addCurve(to: CGPoint(x: r.minX, y: r.minY), control1: CGPoint(x: c - n, y: m * 0.78), control2: CGPoint(x: r.minX, y: m * 0.72))
            p.closeSubpath(); return p
        }
    }
}

// MARK: - Rollers

/// Hours and minutes on two drums, with the numbers before and after just in sight.
struct Rollers: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        TimelineView(.everyMinute) { line in
            let now = world.now(line.date), t = clock(now), n = t.digits.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }, h = n.first ?? 0, m = n.count > 1 ? n[1] : 0
            let half = t.mark != nil
            VStack(spacing: 8) {
                drum(half ? (h + 10) % 12 + 1 : (h + 23) % 24, h, half ? h % 12 + 1 : (h + 1) % 24, tone.ink)
                drum((m + 59) % 60, m, (m + 1) % 60, tone.accent)
            }.padding(12)
            .accessibilityElement(children: .ignore).accessibilityLabel(t.digits + (t.mark.map { " " + $0 } ?? ""))
        }
    }
    private func drum(_ a: Int, _ b: Int, _ c: Int, _ colour: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        return ZStack {
            shape.fill(tone.ink.opacity(tone.light ? 0.10 : 0.13))
            digits(a).scaleEffect(x: 1, y: 0.5).offset(y: -34).opacity(0.42)
            digits(b)
            digits(c).scaleEffect(x: 1, y: 0.5).offset(y: 34).opacity(0.42)
            LinearGradient(stops: [.init(color: .black.opacity(0.44), location: 0), .init(color: .clear, location: 0.32), .init(color: .white.opacity(0.09), location: 0.48), .init(color: .clear, location: 0.66), .init(color: .black.opacity(0.44), location: 1)], startPoint: .top, endPoint: .bottom)
        }
        .foregroundStyle(colour).frame(height: 66).clipShape(shape).overlay { shape.strokeBorder(.black.opacity(0.22), lineWidth: 1) }
    }
    private func digits(_ n: Int) -> some View { Text(n < 10 ? "0\(n)" : "\(n)").font(.system(size: 56, weight: .bold)).monospacedDigit().tracking(-1).fixedSize() }
}

// MARK: - Paper

/// A ruled note held by a strip of tape, in handwriting.
struct PaperNote: View {
    let text: String?, tone: Tone
    var body: some View {
        let empty = (text ?? "").isEmpty
        ZStack(alignment: .top) {
            Canvas { ctx, s in
                for y in stride(from: 51.0, to: s.height - 8, by: 24) { ctx.fill(Path(CGRect(x: 0, y: y, width: s.width, height: 1)), with: .color(tone.ink.opacity(0.13))) }
                ctx.fill(Path(CGRect(x: 34, y: 0, width: 1.2, height: s.height)), with: .color(tone.accent.opacity(0.55)))
            }
            Text(empty ? "Click this note in the Nubloo window to write on it." : text!).font(.custom("Noteworthy-Bold", size: 16)).fontDesign(nil).lineSpacing(24 - 26).foregroundStyle(empty ? tone.soft : tone.ink)
                .padding(.leading, 46).padding(.trailing, 18).padding(.top, 27).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Rectangle().fill(LinearGradient(colors: [tone.accent.opacity(0.78), tone.accent.opacity(0.60)], startPoint: .leading, endPoint: .trailing)).frame(width: 92, height: 21).rotationEffect(.degrees(-2)).shadow(color: .black.opacity(0.22), radius: 1.5, y: 1).offset(y: -3)
        }.allowsHitTesting(false)
    }
}

/// Prints waiting for a picture.
struct EmptyPrint: View {
    let tone: Tone, wide: Bool
    var body: some View {
        let layout = wide ? AnyLayout(HStackLayout(spacing: 26)) : AnyLayout(VStackLayout(spacing: 12))
        layout {
            ZStack { card.rotationEffect(.degrees(-9)).offset(x: -9); card.rotationEffect(.degrees(6)).offset(x: 8) }.frame(width: 90, height: 84)
            VStack(alignment: wide ? .leading : .center, spacing: 2) {
                Text("Your photo").font(.system(size: 14, weight: .bold))
                if wide { Text("Click it in the Nubloo window to choose one.").font(.system(size: 12)).foregroundStyle(tone.soft).fixedSize(horizontal: false, vertical: true) }
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(14)
    }
    private var card: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [tone.accent.opacity(0.95), tone.accent.opacity(0.45)], startPoint: .top, endPoint: .bottom)
                .overlay { Image(systemName: "photo").font(.system(size: 17, weight: .medium)).foregroundStyle(.white.opacity(0.92)) }.padding([.horizontal, .top], 5)
            Color.clear.frame(height: 13)
        }.frame(width: 62, height: 72).background(Color(white: 0.97)).clipShape(RoundedRectangle(cornerRadius: 3)).shadow(color: .black.opacity(0.30), radius: 4, y: 2)
    }
}
