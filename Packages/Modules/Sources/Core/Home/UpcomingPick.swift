import Foundation

/// The releases Home's Upcoming strip shows: from the start of today, 14 days ahead, 20 at most.
public enum UpcomingPick {
    public static let daysAhead = 14
    public static let limit = 20

    /// Start of today to the end of the 14th day ahead.
    public static func range(now: Date, calendar: Calendar) -> DateInterval {
        let start = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: daysAhead + 1, to: start) ?? start
        return DateInterval(start: start, end: end)
    }

    public static func pick(_ days: [CalendarDay], now: Date, calendar: Calendar) -> [CalendarEvent] {
        let range = range(now: now, calendar: calendar)
        let events = days.flatMap(\.events)
            .filter { $0.date >= range.start && $0.date < range.end }
            .sorted { ($0.date, $0.title) < ($1.date, $1.title) }
        return Array(events.prefix(limit))
    }

    /// "Today", "Tomorrow", a short weekday within the week ("Mon"), then weekday and day ("Sat 26").
    public static func dayLabel(for date: Date, now: Date, calendar: Calendar) -> String {
        let today = calendar.startOfDay(for: now)
        let days = calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: date)).day ?? 0
        switch days {
        case 0: return "Today"
        case 1: return "Tomorrow"
        default:
            let weekday = date.formatted(Date.FormatStyle(locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone)
                .weekday(.abbreviated))
            // Built by hand: the locale's own weekday-and-day pattern can put the day first.
            return days < 7 ? weekday : "\(weekday) \(calendar.component(.day, from: date))"
        }
    }
}
