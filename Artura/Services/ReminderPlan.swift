import Foundation

/// When the daily reminders ring, and about which artwork. Dates only: nothing here talks to iOS.
///
/// - The coming days whose artwork is known: one reminder each, which names it.
/// - Later days, if the app stays closed: a reminder without a name, which opens the artwork of that day. iOS
///   can't start a repeating reminder later than today, so these repeat each month, on the days of the month
///   that the named ones leave free; the days they take come back once each, as far as iOS keeps them
///   (64 reminders in all, one of them for the end of the free trial).
enum ReminderPlan {
    struct Item: Equatable {
        var date: DateComponents
        var repeats = false
        /// Position in the days given to `items`; nil for a reminder without a name.
        var named: Int?
    }

    static let limit = 60

    /// `days`: the coming days whose artwork is known, starting today. `minutes`: time chosen, since midnight.
    static func items(days: [Date], minutes: Int, now: Date = Date(), timeZone: TimeZone = .current) -> [Item] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        func at(_ day: Date, monthly: Bool = false) -> DateComponents {
            var parts = calendar.dateComponents(monthly ? [.day] : [.year, .month, .day], from: day)
            // No time zone in the date: the reminder follows the clock of a traveller.
            parts.calendar = Calendar(identifier: .gregorian)
            parts.hour = minutes / 60
            parts.minute = minutes % 60
            return parts
        }
        let today = calendar.startOfDay(for: now)
        let passed = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now) >= minutes

        var items: [Item] = []
        var named = Set<Int>()
        for (index, day) in days.enumerated() where day > today || (day == today && !passed) {
            items.append(Item(date: at(day), named: index))
            named.insert(calendar.component(.day, from: day))
        }
        // The first day without a name.
        let first = days.last.flatMap { calendar.date(byAdding: .day, value: 1, to: $0) } ?? (passed
            ? calendar.date(byAdding: .day, value: 1, to: today) ?? today : today)
        var monthly = Set<Int>()
        for offset in 0..<120 {
            guard items.count < limit, let day = calendar.date(byAdding: .day, value: offset, to: first) else { break }
            let number = calendar.component(.day, from: day)
            if !named.contains(number) {
                if monthly.insert(number).inserted { items.append(Item(date: at(day, monthly: true), repeats: true)) }
            } else {
                items.append(Item(date: at(day)))
            }
        }
        return items
    }
}
