import Foundation

/// A calendar day with no time or time zone, so a planned dinner stays on its day when the family travels.
struct PlanDay: Hashable, Comparable, Codable, Identifiable, Sendable {
    let year: Int
    let month: Int
    let day: Int

    var id: Self { self }

    init(_ date: Date, in timeZone: TimeZone = .current) {
        let parts = Self.calendar(timeZone).dateComponents([.year, .month, .day], from: date)
        year = parts.year ?? 1
        month = parts.month ?? 1
        day = parts.day ?? 1
    }

    static var today: PlanDay { PlanDay(Date()) }

    static func < (first: PlanDay, second: PlanDay) -> Bool {
        (first.year, first.month, first.day) < (second.year, second.month, second.day)
    }

    func adding(_ days: Int) -> PlanDay {
        PlanDay(Self.calendar(.gmt).date(byAdding: .day, value: days, to: date(in: .gmt)) ?? date(in: .gmt), in: .gmt)
    }

    /// This day and the ones after it.
    func days(_ count: Int) -> [PlanDay] { (0..<count).map(adding) }

    /// "Today", "Tomorrow" or the day of the week.
    func name(today: PlanDay = .today) -> String {
        if self == today { return "Today" }
        if self == today.adding(1) { return "Tomorrow" }
        return format(.dateTime.weekday(.wide))
    }

    /// Such as "Dec 28".
    var monthAndDay: String { format(.dateTime.month(.abbreviated).day()) }

    private func format(_ style: Date.FormatStyle) -> String {
        var style = style
        style.timeZone = .gmt
        style.calendar = Self.calendar(.gmt)
        return date(in: .gmt).formatted(style)
    }

    /// Noon, which exists on every day in every time zone.
    private func date(in timeZone: TimeZone) -> Date {
        Self.calendar(timeZone).date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast
    }

    private static func calendar(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}
