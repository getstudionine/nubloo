import Foundation

public typealias RGB = SIMD3<Float>

/// Where the sun is, seen from a place on Earth. Good to about a degree, which is all a picture needs.
public struct SunPosition: Equatable, Sendable {
    /// Degrees above the horizon, negative below it.
    public var elevation: Double
    /// Degrees since the sun was highest: negative before solar noon, positive after, -180 to 180.
    public var hourAngle: Double

    public init(elevation: Double, hourAngle: Double) { self.elevation = elevation; self.hourAngle = hourAngle }

    public init(date: Date, latitude: Double, longitude: Double) {
        let rad = Double.pi / 180
        let n = date.timeIntervalSince1970 / 86400 + 2440587.5 - 2451545.0
        let g = (357.529 + 0.98560028 * n) * rad
        let q = 280.459 + 0.98564736 * n
        let l = (q + 1.915 * sin(g) + 0.020 * sin(2 * g)) * rad
        let e = (23.439 - 0.00000036 * n) * rad
        let declination = asin(sin(e) * sin(l))
        let ascension = atan2(cos(e) * sin(l), cos(l)) / rad
        let sidereal = (18.697374558 + 24.06570982441908 * n) * 15 + longitude
        hourAngle = remainder(sidereal - ascension, 360)
        let lat = latitude * rad
        elevation = asin(sin(lat) * sin(declination) + cos(lat) * cos(declination) * cos(hourAngle * rad)) / rad
    }
}

public enum Moon {
    /// 0 new, 0.5 full, back to 1 at the next new moon.
    public static func phase(_ date: Date) -> Double {
        let days = (date.timeIntervalSince1970 - 947_182_440) / 86400   // the new moon of 2000-01-06 18:14 UTC
        let p = (days / 29.530588853).truncatingRemainder(dividingBy: 1)
        return p < 0 ? p + 1 : p
    }
}

/// The colours of a clear sky for a height of the sun, with clouds turning it grey.
public struct SkyColours: Equatable, Sendable {
    public var zenith, middle, horizon, sun: RGB
    /// 0 by day, 1 when the stars are out.
    public var night: Float

    private static let keys: [(Double, RGB, RGB, RGB, RGB)] = [
        (-18, [0.010, 0.016, 0.050], [0.024, 0.040, 0.105], [0.060, 0.085, 0.170], [0.50, 0.58, 0.80]),
        (-10, [0.022, 0.040, 0.125], [0.075, 0.095, 0.240], [0.235, 0.190, 0.330], [0.75, 0.50, 0.55]),
        (-4, [0.070, 0.115, 0.290], [0.310, 0.250, 0.440], [0.900, 0.440, 0.340], [1.00, 0.50, 0.32]),
        (1, [0.150, 0.250, 0.500], [0.620, 0.450, 0.550], [1.000, 0.620, 0.360], [1.00, 0.62, 0.32]),
        (8, [0.190, 0.390, 0.700], [0.520, 0.650, 0.800], [0.980, 0.830, 0.640], [1.00, 0.84, 0.58]),
        (28, [0.110, 0.350, 0.730], [0.340, 0.610, 0.890], [0.740, 0.870, 0.960], [1.00, 0.96, 0.86]),
    ]

    public init(elevation: Double, cloud: Double) {
        let k = Self.keys
        let e = min(max(elevation, k[0].0), k[k.count - 1].0)
        let i = min(max(1, k.firstIndex { $0.0 >= e } ?? 1), k.count - 1)
        let a = k[i - 1], b = k[i], t = Float((e - a.0) / (b.0 - a.0))
        func mix(_ x: RGB, _ y: RGB) -> RGB { x + (y - x) * t }
        zenith = mix(a.1, b.1); middle = mix(a.2, b.2); horizon = mix(a.3, b.3); sun = mix(a.4, b.4)
        night = Float(min(max((-4 - elevation) / 8, 0), 1))
        // An overcast sky is flat and grey, at the brightness it had.
        let grey = Float(max(0, cloud - 0.5) * 2 * 0.72)
        func dull(_ c: RGB) -> RGB {
            let l = c.x * 0.3 + c.y * 0.55 + c.z * 0.15
            return c + (RGB(l * 0.90, l * 0.96, l * 1.05) - c) * grey
        }
        zenith = dull(zenith); middle = dull(middle); horizon = dull(horizon)
        sun *= 1 - grey * 0.6
    }
}
