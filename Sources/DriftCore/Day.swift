import Foundation

public enum SunTimes {
    /// Sunrise and sunset between two moments, nil for one that does not happen (far north or south).
    public static func between(_ start: Date, _ end: Date, latitude: Double, longitude: Double) -> (rise: Date?, set: Date?) {
        var rise: Date?, set: Date?
        func height(_ d: Date) -> Double { SunPosition(date: d, latitude: latitude, longitude: longitude).elevation + 0.833 }
        var t = start, before = height(start)
        while t < end {
            let next = min(t.addingTimeInterval(300), end), now = height(next)
            if before < 0, now >= 0, rise == nil { rise = t.addingTimeInterval(300 * -before / (now - before)) }
            if before >= 0, now < 0, set == nil { set = t.addingTimeInterval(300 * before / (before - now)) }
            t = next; before = now
        }
        return (rise, set)
    }
}

public enum TimeWords {
    private static let hours = ["twelve", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven"]
    private static let parts = ["", "five", "ten", "quarter", "twenty", "twenty-five", "half"]

    /// The time as people say it, to the nearest five minutes: "twenty to five".
    public static func say(hour: Int, minute: Int) -> String {
        let five = (minute + 2) / 5, h = five > 6 ? hour + 1 : hour, name = hours[h % 12]
        switch five {
        case 0, 12: return h % 24 == 0 ? "midnight" : h % 24 == 12 ? "midday" : "\(name) o’clock"
        case 1...6: return "\(parts[five]) past \(name)"
        default: return "\(parts[12 - five]) to \(name)"
        }
    }
}

extension Moon {
    public static func name(_ phase: Double) -> String {
        switch phase {
        case ..<0.03, 0.97...: return "New moon"
        case ..<0.22: return "Waxing crescent"
        case ..<0.28: return "First quarter"
        case ..<0.47: return "Waxing gibbous"
        case ..<0.53: return "Full moon"
        case ..<0.72: return "Waning gibbous"
        case ..<0.78: return "Last quarter"
        default: return "Waning crescent"
        }
    }
}
