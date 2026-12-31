import AppKit
import NublooCore
import SwiftUI

/// The time across the sky. On a wallpaper with a peak it stands behind the mountain.
struct BigClock: View {
    @ObservedObject var world: World; let tone: Tone, heavy: Bool
    var body: some View {
        TimelineView(.everyMinute) { line in
            let now = world.now(line.date)
            VStack(spacing: heavy ? -8 : 0) {
                Text(now, format: .dateTime.weekday(.wide).day().month(.wide)).font(.system(size: 24, weight: .semibold)).opacity(0.85)
                Text(clock(now).digits).font(.system(size: heavy ? 420 : 430, weight: heavy ? .bold : .light).width(.compressed)).monospacedDigit().tracking(heavy ? 0 : 4)
                    .lineLimit(1).minimumScaleFactor(0.4).frame(height: 380)
                    .foregroundStyle(LinearGradient(colors: heavy ? [tone.ink.opacity(0.62), tone.ink.opacity(0.95)] : [tone.ink, tone.ink], startPoint: .top, endPoint: .bottom))
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct Planner: View {
    @ObservedObject var world: World
    @ObservedObject var agenda: Agenda
    let tone: Tone
    var body: some View {
        TimelineView(.everyMinute) { line in
            let now = world.now(line.date)
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: -4) {
                        Text(now, format: .dateTime.weekday(.wide)).font(.system(size: 14, weight: .bold)).foregroundStyle(tone.accent)
                        Text(now, format: .dateTime.day()).font(.system(size: 62, weight: .bold)).tracking(-2)
                    }
                    Spacer()
                    MonthFace(world: world, tone: tone).frame(width: 140, height: 136)
                }
                Rectangle().fill(tone.faint).frame(height: 1)
                if !agenda.allowed {
                    Button { agenda.ask() } label: { EmptyNote(symbol: "calendar", title: "Show your calendar", line: "Click to let Nubloo read it. It stays on this Mac.", tone: tone) }.buttonStyle(.plain)
                } else if agenda.today.isEmpty {
                    EmptyNote(symbol: "sun.max", title: "Nothing more today", line: "New events show up here by themselves.", tone: tone)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(agenda.today) { e in
                            HStack(spacing: 9) {
                                Capsule().fill(e.colour).frame(width: 4, height: 27)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(e.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                                    Text(e.allDay ? "All day" : e.start.formatted(date: .omitted, time: .shortened)).font(.system(size: 11)).foregroundStyle(tone.soft)
                                }
                            }
                        }
                        Spacer(minLength: 0)
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

struct TaskList: View {
    @ObservedObject var world: World
    @ObservedObject var agenda: Agenda
    let tone: Tone
    private func day(_ d: Date) -> String {
        let c = Calendar.current, now = world.now()
        if d < c.startOfDay(for: now) { return "Overdue" }
        return c.isDate(d, inSameDayAs: now) ? "Today" : c.isDate(d, inSameDayAs: now.addingTimeInterval(86400)) ? "Tomorrow" : d.formatted(.dateTime.weekday(.wide).day().month())
    }
    var body: some View {
        let few = Array(agenda.tasks.prefix(5))
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                Image(systemName: "list.bullet").font(.system(size: 14, weight: .bold)).foregroundStyle(tone.onAccent).frame(width: 31, height: 31).background(tone.accent, in: Circle())
                Text("Reminders").font(.system(size: 17, weight: .bold)).foregroundStyle(tone.accent); Spacer()
                if agenda.allowedTasks { Text("\(agenda.tasks.count)").font(.system(size: 24, weight: .bold)).monospacedDigit() }
            }
            if !agenda.allowedTasks {
                Button { agenda.askReminders() } label: { EmptyNote(symbol: "checklist", title: "Show your reminders", line: "Click to let Nubloo read them. They stay on this Mac.", tone: tone) }.buttonStyle(.plain)
            } else if few.isEmpty {
                EmptyNote(symbol: "checkmark.circle", title: "All done", line: "New reminders show up here by themselves.", tone: tone)
            } else {
                ForEach(few) { t in
                    HStack(spacing: 10) {
                        Button { agenda.finish(t) } label: { Circle().strokeBorder(tone.soft, lineWidth: 1.5).frame(width: 17, height: 17).contentShape(Circle().inset(by: -5)) }.buttonStyle(.plain).accessibilityLabel("Complete \(t.title)")
                        VStack(alignment: .leading, spacing: 0) {
                            Text(t.title).font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                            Text(t.due.map(day) ?? "No date").font(.system(size: 11)).foregroundStyle(tone.soft)
                        }
                    }.frame(height: 34)
                    if t.id != few.last?.id { Rectangle().fill(tone.faint).frame(height: 1).padding(.leading, 27) }
                }
                Spacer(minLength: 0)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct PhotoFace: View {
    let file: String?, tone: Tone, wide: Bool
    private static let kept = NSCache<NSString, CGImage>()
    private var image: CGImage? {
        guard let file else { return nil }
        if let i = Self.kept.object(forKey: file as NSString) { return i }
        guard let i = Pictures.small(file) else { return nil }
        Self.kept.setObject(i, forKey: file as NSString); return i
    }
    var body: some View {
        if let image {
            let photo = Color.clear.overlay { Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fill) }.clipped()
            // In a light style it is a print with a border; in the others the photo goes to the edge.
            if tone.light {
                photo.overlay { RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(.black.opacity(0.16)) }
                    .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous)).padding([.horizontal, .top], 9).padding(.bottom, wide ? 9 : 26)
            } else { photo.overlay { LinearGradient(colors: [.white.opacity(0.10), .clear, .black.opacity(0.18)], startPoint: .topLeading, endPoint: .bottomTrailing) } }
        } else {
            EmptyPrint(tone: tone, wide: wide)
        }
    }
}

struct SunriseFace: View {
    @ObservedObject var world: World; let tone: Tone
    var body: some View {
        TimelineView(.everyMinute) { line in
            let now = world.now(line.date), t = world.sunTimes(on: now), up = t.rise.map { now < $0 } ?? false
            let next = up ? t.rise : t.set, other = up ? t.set : t.rise
            VStack(alignment: .leading, spacing: 3) {
                Label(up ? "Sunrise" : "Sunset", systemImage: up ? "sunrise.fill" : "sunset.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(tone.accent)
                Text(next?.formatted(date: .omitted, time: .shortened) ?? "None today").font(.system(size: 25, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
                SunLine(world: world, now: now, tone: tone).frame(maxHeight: .infinity)
                if let other { Text("\(up ? "Sunset" : "Sunrise") \(other.formatted(date: .omitted, time: .shortened))").font(.system(size: 11, weight: .medium)).foregroundStyle(tone.soft).lineLimit(1) }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}
