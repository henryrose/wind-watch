import Foundation

/// The sailable-wind nudge (text-to-sail-upcoming §3–4): the earliest run of ≥ 2 daylight hours at 7–20 kn in the
/// next 48 h, as one line `Looks sailable Thu afternoon · 12–15 kn W`. A port of web `sailableWindow`
/// (`web/lib/derive.js`); `fixtures/sailable-cases.json` pins both.
public struct SailableWindow: Equatable, Sendable {
    public var from: Int
    public var to: Int
    public var lo: Int
    public var hi: Int
    public var dirFrom: Int
    public var text: String

    public static let link = "see who's going →"

    public static func find(_ f: Forecast, now: Date, lo: Int = 7, hi: Int = 20, minHours: Int = 2, within: Int = 48) -> SailableWindow? {
        let hourS = 3600.0
        let first = max(0, Int((now.timeIntervalSince(f.start) / hourS).rounded(.down)))
        let last = min(f.hours.count - 1, first + within - 1)
        guard first <= last else { return nil }
        func hourAt(_ i: Int) -> Date { f.start.addingTimeInterval(Double(i) * hourS) }
        func ok(_ i: Int) -> Bool {
            let h = f.hours[i]
            return h.kn >= lo && h.kn <= hi && dayFraction(hourAt(i).addingTimeInterval(hourS / 2), sun: f.sun) >= 1
        }
        var i = first
        while i <= last {
            if !ok(i) { i += 1; continue }
            var j = i
            while j + 1 <= last && ok(j + 1) { j += 1 }
            if j - i + 1 >= minHours {
                let run = f.hours[i...j]
                let a = run.map(\.kn).min()!, b = run.map(\.kn).max()!
                let dir = vectorMeanDir(run.map(\.dirFrom))
                let when = phrase(hourAt((i + j) / 2), now: now, tz: f.timeZone)
                let speed = a == b ? "\(a) kn" : "\(a)–\(b) kn"
                return SailableWindow(from: i, to: j, lo: a, hi: b, dirFrom: dir,
                                      text: "Looks sailable \(when) · \(speed) \(Compass.label(from: dir))")
            }
            i = j + 1
        }
        return nil
    }

    /// Web `dayFraction`: 1 between sunrise and sunset, ramps through civil twilight, 0 otherwise.
    static func dayFraction(_ t: Date, sun: [Forecast.SunDay]) -> Double {
        for d in sun {
            if t >= d.sunrise && t <= d.sunset { return 1 }
            if t >= d.civilDawn && t < d.sunrise { return t.timeIntervalSince(d.civilDawn) / d.sunrise.timeIntervalSince(d.civilDawn) }
            if t > d.sunset && t <= d.civilDusk { return 1 - t.timeIntervalSince(d.sunset) / d.civilDusk.timeIntervalSince(d.sunset) }
        }
        return 0
    }

    static func vectorMeanDir(_ dirs: [Int]) -> Int {
        var x = 0.0, y = 0.0
        for d in dirs { x += cos(Double(d) * .pi / 180); y += sin(Double(d) * .pi / 180) }
        let deg = Int((atan2(y, x) * 180 / .pi).rounded())
        return ((deg % 360) + 360) % 360
    }

    /// Web `relativeTimePhrase` for times at or after `now` (a window never starts in the past):
    /// `now`, `this afternoon`, `tomorrow morning`, `Thu evening`, `around midnight`, `overnight`.
    static func phrase(_ at: Date, now: Date, tz: TimeZone) -> String {
        if Int((at.timeIntervalSince1970 / 3600).rounded(.down)) == Int((now.timeIntervalSince1970 / 3600).rounded(.down)) { return "now" }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let h = cal.component(.hour, from: at)
        let d = NextSailCopy.dayDiff(at, now, tz: tz)
        let band: String
        var nightDay = d
        switch h {
        case 5..<12: band = "morning"
        case 12..<17: band = "afternoon"
        case 17..<22: band = "evening"
        case 22...: band = "around midnight"
        case 0..<2: band = "around midnight"; nightDay = d - 1
        default: band = "overnight"; nightDay = d - 1
        }
        let night = band == "around midnight" || band == "overnight"
        if night {
            if nightDay <= 0 { return band }
            if nightDay == 1 { return "tomorrow night" }
            return "\(weekday(now.addingTimeInterval(Double(nightDay) * 86_400), tz: tz)) night"
        }
        if d <= 0 { return "this \(band)" }
        if d == 1 { return "tomorrow \(band)" }
        return "\(weekday(at, tz: tz)) \(band)"
    }

    static func weekday(_ date: Date, tz: TimeZone) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US")
        f.timeZone = tz
        f.dateFormat = "EEE"
        return f.string(from: date)
    }
}
