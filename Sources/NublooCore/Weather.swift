import Foundation

/// A place, taken from the Mac's time zone, so no location permission is needed. It is the zone's main city, which
/// can be far from the Mac in a wide zone.
public struct Place: Equatable, Sendable {
    public var name: String, latitude: Double, longitude: Double

    public init(name: String, latitude: Double, longitude: Double) {
        self.name = name; self.latitude = latitude; self.longitude = longitude
    }

    /// `table` is macOS' own /usr/share/zoneinfo/zone.tab.
    public init?(zone: String, table: String) {
        for line in table.split(separator: "\n") where !line.hasPrefix("#") {
            let f = line.split(separator: "\t")
            guard f.count >= 3, f[2] == zone, let (lat, lon) = Self.coordinates(String(f[1])) else { continue }
            self.init(name: zone.split(separator: "/").last!.replacingOccurrences(of: "_", with: " "), latitude: lat, longitude: lon)
            return
        }
        return nil
    }

    /// "+4439-06336" or "+404251-0740023": degrees, minutes and maybe seconds.
    static func coordinates(_ s: String) -> (Double, Double)? {
        guard let split = s.dropFirst().firstIndex(where: { $0 == "+" || $0 == "-" }) else { return nil }
        func degrees(_ t: Substring, _ whole: Int) -> Double? {
            let d = t.dropFirst(), rest = d.dropFirst(whole)
            guard let a = Double(d.prefix(whole)), let m = Double(rest.prefix(2)) else { return nil }
            let v = a + m / 60 + (Double(rest.dropFirst(2)) ?? 0) / 3600
            return t.first == "-" ? -v : v
        }
        guard let lat = degrees(s[..<split], 2), let lon = degrees(s[split...], 3) else { return nil }
        return (lat, lon)
    }
}

/// The weather now, from open-meteo.com. Temperatures in Celsius.
public struct Weather: Equatable, Sendable {
    public var temperature: Double, feelsLike: Double, high: Double, low: Double
    public var code: Int, cloud: Double, wind: Double
    public struct Hour: Equatable, Sendable {
        public var date: Date, temperature: Double, code: Int
        public init(date: Date, temperature: Double, code: Int) { self.date = date; self.temperature = temperature; self.code = code }
    }
    public struct Day: Equatable, Sendable {
        public var date: Date, high: Double, low: Double, code: Int
        public init(date: Date, high: Double, low: Double, code: Int) { self.date = date; self.high = high; self.low = low; self.code = code }
    }
    /// The next 12 hours and 6 days, this one first.
    public var hours: [Hour] = [], days: [Day] = []

    public init(temperature: Double, feelsLike: Double, high: Double, low: Double, code: Int, cloud: Double, wind: Double) {
        self.temperature = temperature; self.feelsLike = feelsLike; self.high = high; self.low = low
        self.code = code; self.cloud = cloud; self.wind = wind
    }

    public static func url(_ p: Place) -> URL {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [
            .init(name: "latitude", value: String(format: "%.2f", p.latitude)),
            .init(name: "longitude", value: String(format: "%.2f", p.longitude)),
            .init(name: "current", value: "temperature_2m,apparent_temperature,weather_code,cloud_cover,wind_speed_10m"),
            .init(name: "hourly", value: "temperature_2m,weather_code"), .init(name: "forecast_hours", value: "12"),
            .init(name: "daily", value: "temperature_2m_max,temperature_2m_min,weather_code"), .init(name: "forecast_days", value: "6"),
            .init(name: "timezone", value: "auto"), .init(name: "timeformat", value: "unixtime"),
        ]
        return c.url!
    }

    public init?(json: Data) {
        struct Reply: Decodable {
            struct Current: Decodable {
                var temperature_2m, apparent_temperature, cloud_cover, wind_speed_10m: Double; var weather_code: Int
            }
            struct Hourly: Decodable { var time: [Double], temperature_2m: [Double], weather_code: [Int] }
            struct Daily: Decodable { var time: [Double], temperature_2m_max, temperature_2m_min: [Double], weather_code: [Int] }
            var current: Current, hourly: Hourly, daily: Daily
        }
        guard let r = try? JSONDecoder().decode(Reply.self, from: json),
              let high = r.daily.temperature_2m_max.first, let low = r.daily.temperature_2m_min.first else { return nil }
        self.init(temperature: r.current.temperature_2m, feelsLike: r.current.apparent_temperature, high: high, low: low,
                  code: r.current.weather_code, cloud: r.current.cloud_cover / 100, wind: r.current.wind_speed_10m)
        let h = r.hourly, d = r.daily
        hours = zip(h.time, zip(h.temperature_2m, h.weather_code)).map { Hour(date: Date(timeIntervalSince1970: $0), temperature: $1.0, code: $1.1) }
        days = zip(zip(d.time, d.weather_code), zip(d.temperature_2m_max, d.temperature_2m_min)).map {
            Day(date: Date(timeIntervalSince1970: $0.0), high: $1.0, low: $1.1, code: $0.1)
        }
    }

    /// 0 to 1, from the WMO weather code.
    public var rain: Double {
        switch code {
        case 51, 56: return 0.25
        case 53, 57, 61, 66, 80: return 0.45
        case 55, 63, 81: return 0.7
        case 65, 67, 82, 95, 96, 99: return 1
        default: return 0
        }
    }
    public var snow: Double {
        switch code { case 71, 77, 85: return 0.4; case 73: return 0.7; case 75, 86: return 1; default: return 0 }
    }
    public var fog: Double { code == 45 || code == 48 ? 1 : 0 }

    public var words: String {
        switch code {
        case 0: return "Clear"
        case 1: return "Mostly clear"
        case 2: return "Partly cloudy"
        case 3: return "Cloudy"
        case 45, 48: return "Fog"
        case 51...57: return "Drizzle"
        case 61...67: return "Rain"
        case 71...77: return "Snow"
        case 80...82: return "Showers"
        case 85, 86: return "Snow showers"
        case 95...99: return "Thunderstorm"
        default: return "–"
        }
    }

    public func symbol(night: Bool) -> String { Self.symbol(code, night: night) }
    public static func symbol(_ code: Int, night: Bool) -> String {
        switch code {
        case 0, 1: return night ? "moon.stars.fill" : "sun.max.fill"
        case 2: return night ? "cloud.moon.fill" : "cloud.sun.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...57: return "cloud.drizzle.fill"
        case 61...67, 80...82: return "cloud.rain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }
}
