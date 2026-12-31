import NublooCore
import Foundation

var failed = 0
func check(_ name: String, _ ok: Bool) { print(ok ? "ok    \(name)" : "FAIL  \(name)"); if !ok { failed += 1 } }
let iso = ISO8601DateFormatter()
func sun(_ d: String, _ lat: Double, _ lon: Double) -> SunPosition { SunPosition(date: iso.date(from: d)!, latitude: lat, longitude: lon) }

// Known skies: the equinox at noon on the equator, midsummer and midwinter noon in London, a London midnight.
check("equinox noon is overhead", sun("2026-03-20T12:07:00Z", 0, 0).elevation > 88.5)
check("London midsummer noon is 62", abs(sun("2026-06-21T12:02:00Z", 51.5, -0.12).elevation - 61.9) < 0.6)
check("London midwinter noon is 15", abs(sun("2026-12-21T11:59:00Z", 51.5, -0.12).elevation - 15.1) < 0.6)
check("night is below the horizon", sun("2026-12-21T00:00:00Z", 51.5, -0.12).elevation < -50)
check("morning is before noon", sun("2026-06-21T07:00:00Z", 51.5, -0.12).hourAngle < -60)
check("evening is after noon", sun("2026-06-21T18:00:00Z", 51.5, -0.12).hourAngle > 60)
check("Halifax sunset 2026-12-30 is about 20:44 UTC", abs(sun("2026-12-30T20:44:00Z", 44.65, -63.6).elevation + 0.83) < 0.8)
check("full moon 2026-12-24", abs(Moon.phase(iso.date(from: "2026-12-24T01:28:00Z")!) - 0.5) < 0.03)
check("new moon 2026-08-12 (eclipse)", { let p = Moon.phase(iso.date(from: "2026-08-12T17:37:00Z")!); return min(p, 1 - p) < 0.03 }())

check("stars only at night", SkyColours(elevation: 20, cloud: 0).night == 0 && SkyColours(elevation: -20, cloud: 0).night == 1)
check("no jump between colours", stride(from: -25.0, to: 60, by: 0.1).allSatisfy {
    let a = SkyColours(elevation: $0, cloud: 0), b = SkyColours(elevation: $0 + 0.1, cloud: 0)
    let d = a.horizon - b.horizon; return max(abs(d.x), abs(d.y), abs(d.z)) < 0.02
})
check("overcast is greyer", { let a = SkyColours(elevation: 30, cloud: 0).zenith, b = SkyColours(elevation: 30, cloud: 1).zenith
    return b.z - b.x < a.z - a.x }())

let table = "#c\nCA\t+4439-06336\tAmerica/Halifax\tAtlantic\nUS\t+404251-0740023\tAmerica/New_York\tEastern\nAU\t-3352+15113\tAustralia/Sydney\n"
check("Halifax", { let p = Place(zone: "America/Halifax", table: table)!; return abs(p.latitude - 44.65) < 0.01 && abs(p.longitude + 63.6) < 0.01 }())
check("New York with seconds", { let p = Place(zone: "America/New_York", table: table)!; return p.name == "New York" && abs(p.longitude + 74.006) < 0.01 }())
check("Sydney is south and east", { let p = Place(zone: "Australia/Sydney", table: table)!; return p.latitude < -33 && p.longitude > 151 }())
check("unknown zone", Place(zone: "Mars/Base", table: table) == nil)

let json = #"{"current":{"temperature_2m":5.6,"apparent_temperature":-0.7,"weather_code":63,"cloud_cover":48,"wind_speed_10m":32.8},"hourly":{"time":[1798664400,1798668000],"temperature_2m":[5.6,5.1],"weather_code":[63,3]},"daily":{"time":[1798603200],"temperature_2m_max":[11.2],"temperature_2m_min":[0.4],"weather_code":[63]}}"#
let w = Weather(json: Data(json.utf8))
check("weather reads", w?.temperature == 5.6 && w?.high == 11.2 && w?.cloud == 0.48 && w?.words == "Rain" && w?.rain == 0.7 && w?.snow == 0)
check("hours and days read", w?.hours.count == 2 && w?.hours[1].code == 3 && w?.days.first?.low == 0.4)
let times = SunTimes.between(iso.date(from: "2026-12-30T04:00:00Z")!, iso.date(from: "2026-12-31T04:00:00Z")!, latitude: 44.65, longitude: -63.6)
check("Halifax sunrise and sunset", times.rise.map { abs($0.timeIntervalSince(iso.date(from: "2026-12-30T11:51:00Z")!)) < 300 } == true
      && times.set.map { abs($0.timeIntervalSince(iso.date(from: "2026-12-30T20:43:00Z")!)) < 300 } == true)
check("no sunrise in the polar night", SunTimes.between(iso.date(from: "2026-12-21T00:00:00Z")!, iso.date(from: "2026-12-22T00:00:00Z")!, latitude: 78, longitude: 15).rise == nil)
check("time in words", TimeWords.say(hour: 16, minute: 41) == "twenty to five" && TimeWords.say(hour: 9, minute: 30) == "half past nine"
      && TimeWords.say(hour: 23, minute: 58) == "midnight" && TimeWords.say(hour: 11, minute: 59) == "midday" && TimeWords.say(hour: 13, minute: 1) == "one o’clock"
      && TimeWords.say(hour: 12, minute: 45) == "quarter to one" && TimeWords.say(hour: 0, minute: 4) == "five past twelve")
check("bad weather is refused", Weather(json: Data("{}".utf8)) == nil)
let bing = Bing.photos(Data(#"{"images":[{"urlbase":"/th?id=OHR.Fox_EN-US1","title":"","copyright":"A fox (© Someone/Agency)","wp":true},{"urlbase":"/th?id=../x","wp":true},{"urlbase":"/th?id=OHR.No_EN-US2","wp":false}]}"#.utf8))
check("the list from Bing", bing?.count == 1 && bing?[0].id == "OHR.Fox_EN-US1" && bing?[0].title == "A fox" && bing?[0].by == "© Someone/Agency")
check("a broken list is refused", Bing.photos(Data("<html>".utf8)) == nil)
check("only plain names make an address", Bing.full("OHR.X/../y") == nil && Bing.full("OHR.X&a=1") == nil && Bing.full("OHR.Fox_EN-US1")?.absoluteString == "https://www.bing.com/th?id=OHR.Fox_EN-US1_UHD.jpg")
// A blue sky over a dark hill that is highest in the middle.
let (sw, sh) = (256, 144), hill = { (x: Int) in 56 + abs(x - 128) / 3 }
let view = (0..<sh).flatMap { y in (0..<sw).flatMap { x -> [UInt8] in y < hill(x) ? [90, 140, UInt8(100 + y), 255] : [30, 40, 30, 255] } }
let sky = Skyline(pixels: view, width: sw, height: sh)
check("the end of the sky", sky.map { s in (8..<248).allSatisfy { abs(s.line[$0] - Double(hill($0)) / 144) < 0.03 } } == true)
check("the skyline on the screen", sky.map { abs($0.height(0.5, aspect: 256.0 / 144) - ((56.0 / 144 - 0.5) / 0.965 + 0.5)) < 0.03 } == true)
check("no sky, no skyline", Skyline(pixels: (0..<(sw * sh)).flatMap { i -> [UInt8] in i % 2 == 0 ? [20, 60, 20, 255] : [120, 160, 90, 255] }, width: sw, height: sh) == nil)
// This Mac's two screens: the main one, and a second one below it.
let main = CGRect(x: 0, y: 0, width: 1920, height: 1050), below = CGRect(x: 220, y: -956, width: 1470, height: 924)
check("a maximised window hides the main screen", Cover.hides(free: main, mainHeight: 1080, windows: [CGRect(x: 0, y: 30, width: 1920, height: 1050)]))
check("and not the other one", !Cover.hides(free: below, mainHeight: 1080, windows: [CGRect(x: 0, y: 30, width: 1920, height: 1050)]))
check("a window on the second screen hides it", Cover.hides(free: below, mainHeight: 1080, windows: [CGRect(x: 220, y: 1112, width: 1470, height: 924)]))
check("half a screen hides nothing", !Cover.hides(free: main, mainHeight: 1080, windows: [CGRect(x: 0, y: 30, width: 960, height: 1050)]))
// Pulse, fed made-up sound.
func hum(_ hz: Double, _ seconds: Double, _ loud: Float = 0.3) -> [Float] {
    let step = 2 * Double.pi * hz / 48_000
    return (0..<Int(seconds * 48_000)).map { (i: Int) -> Float in loud * Float(sin(step * Double(i))) }
}
func heard(_ sound: [Float]) -> PulseMeter { let m = PulseMeter(rate: 48_000); m.feed(sound); return m }
func strongest(_ hz: Double) -> Int { let l = heard(hum(hz, 1)).levels; return l.firstIndex(of: l.max()!)! }
let bassAt = strongest(60), voiceAt = strongest(700), trebleAt = strongest(9000)
check("bass comes first and treble last", bassAt <= 1 && voiceAt >= 4 && voiceAt <= 7 && trebleAt >= 10)
let quiet = heard([Float](repeating: 0, count: 48_000))
check("silence is still", !quiet.hears && quiet.beat == 0 && quiet.levels.max()! == 0)
let loudest = heard(hum(200, 2, 0.5)).levels.max()!, softest = heard(hum(200, 2, 0.02)).levels.max()!
check("quiet songs move as much as loud ones", abs(loudest - softest) < 0.05)
var bar = hum(1500, 0.5, 0.05)
for (i, k) in hum(62, 0.12).enumerated() { bar[i] += k * (1 - Float(i) / 5760) }
let drum = PulseMeter(rate: 48_000)
var beats = 0, before: Float = 0
for _ in 0..<16 {
    for i in stride(from: 0, to: bar.count, by: 480) {
        drum.feed(Array(bar[i..<min(i + 480, bar.count)]))
        if drum.beat == 1, before < 1 { beats += 1 }
        before = drum.beat
    }
}
check("16 drum beats are heard as 14 to 17, heard \(beats)", (14...17).contains(beats))
let hiss = heard((0..<96_000).map { (_: Int) -> Float in Float.random(in: -1...1) })
check("levels stay between 0 and 1", hiss.levels.allSatisfy { $0 >= 0 && $0 <= 1 })
print(failed == 0 ? "all passed" : "\(failed) failed"); exit(failed == 0 ? 0 : 1)
