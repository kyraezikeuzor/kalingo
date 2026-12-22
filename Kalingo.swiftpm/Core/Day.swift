import Foundation

/// A calendar date with no time or zone, like "2026-12-22". Lessons are counted in these,
/// so daylight saving and time zone changes can't create or lose a day.
struct Day: Codable, Hashable, Comparable, Sendable, CustomStringConvertible {
    /// Days since 1970-01-01.
    let number: Int

    init(number: Int) { self.number = number }

    init(_ date: Date, in zone: TimeZone = .current) {
        number = Int(((date.timeIntervalSince1970 + Double(zone.secondsFromGMT(for: date))) / 86_400).rounded(.down))
    }

    private static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    /// 1 = Sunday ... 7 = Saturday, as in Calendar.
    var weekday: Int { ((number + 4) % 7 + 7) % 7 + 1 }
    var components: DateComponents {
        Self.utc.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: Double(number) * 86_400))
    }
    var description: String {
        let c = components
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    static func < (a: Day, b: Day) -> Bool { a.number < b.number }
    static func + (a: Day, n: Int) -> Day { Day(number: a.number + n) }
    static func - (a: Day, b: Day) -> Int { a.number - b.number }

    init(from decoder: Decoder) throws { number = try decoder.singleValueContainer().decode(Int.self) }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(number)
    }
}

/// The moment something happens. Passed in everywhere so tests can choose it.
struct Moment: Sendable {
    let date: Date
    let zone: TimeZone
    init(_ date: Date = Date(), zone: TimeZone = .current) { self.date = date; self.zone = zone }
    var day: Day { Day(date, in: zone) }
    var hour: Int {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        return c.component(.hour, from: date)
    }
}
