import Foundation

/// Friday as Muslims count it: from maghrib on Thursday until maghrib on Friday.
@MainActor
enum Friday {
    /// What the floating counter shows: salawat on Friday, istighfar the rest of the week.
    static func counterDhikr(at now: Date) -> Dhikr { contains(now) ? salawat : istighfar }

    static func contains(_ now: Date, zone: TimeZone = .current) -> Bool {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        switch cal.component(.weekday, from: now) {
        case 5: return now >= maghrib(on: now, zone: zone)
        case 6: return now < maghrib(on: now, zone: zone)
        default: return false
        }
    }

    /// Sunset in the main city of the Mac's time zone, worked out offline and without asking for your location.
    /// It's 18:00 when the city isn't known or the sun doesn't set there that day.
    static func maghrib(on day: Date, zone: TimeZone = .current) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let noon = cal.date(bySettingHour: 12, minute: 0, second: 0, of: day)!
        return place(zone.identifier).flatMap { sunset(noon: noon, latitude: $0.latitude, longitude: $0.longitude) }
            ?? noon.addingTimeInterval(6 * 3600)
    }

    /// The standard sunrise equation, good to about a minute or two. `noon` is midday on the clock there.
    private static func sunset(noon: Date, latitude: Double, longitude: Double) -> Date? {
        let rad = Double.pi / 180
        let j2000 = 946_728_000.0 // 1 January 2000, 12:00 UTC
        // The solar noon closest to midday on the clock.
        let n = ((noon.timeIntervalSince1970 - j2000) / 86400 + longitude / 360).rounded()
        let mean = n - longitude / 360
        let m = (357.5291 + 0.98560028 * mean) * rad
        let center = 1.9148 * sin(m) + 0.02 * sin(2 * m) + 0.0003 * sin(3 * m)
        let sun = m + (center + 180 + 102.9372) * rad
        let transit = mean + 0.0053 * sin(m) - 0.0069 * sin(2 * sun)
        let tilt = asin(sin(sun) * sin(23.4397 * rad))
        // The sun has set once its top edge is gone, 0.833 degrees below the horizon.
        let x = (sin(-0.833 * rad) - sin(latitude * rad) * sin(tilt)) / (cos(latitude * rad) * cos(tilt))
        guard abs(x) <= 1 else { return nil }
        return Date(timeIntervalSince1970: j2000 + (transit + acos(x) / (2 * .pi)) * 86400)
    }

    // MARK: Where the time zone is

    typealias Place = (latitude: Double, longitude: Double)
    private static var found: [String: Place?] = [:]

    /// macOS keeps a table of every time zone's main city, with lines like "DZ  +3647+00303  Africa/Algiers".
    private static func place(_ zone: String) -> Place? {
        if let known = found[zone] { return known }
        let table = (try? String(contentsOfFile: "/usr/share/zoneinfo/zone.tab", encoding: .utf8)) ?? ""
        let row = table.split(separator: "\n").lazy.map { $0.split(separator: "\t") }
            .first { $0.count > 2 && !$0[0].hasPrefix("#") && $0[2] == zone }
        let place = row.flatMap { coordinates(String($0[1])) }
        found[zone] = .some(place)
        return place
    }

    /// Reads "+3647+00303", or "+404251-0740023" when it has seconds too.
    private static func coordinates(_ s: String) -> Place? {
        guard let split = s.dropFirst().firstIndex(where: { $0 == "+" || $0 == "-" }) else { return nil }
        func degrees(_ part: Substring, _ digits: Int) -> Double? {
            let n = part.dropFirst()
            guard let d = Double(n.prefix(digits)), let m = Double(n.dropFirst(digits).prefix(2)) else { return nil }
            let sec = Double(n.dropFirst(digits + 2)) ?? 0
            return (part.first == "-" ? -1 : 1) * (d + m / 60 + sec / 3600)
        }
        guard let lat = degrees(s[..<split], 2), let lon = degrees(s[split...], 3) else { return nil }
        return (lat, lon)
    }
}
