import Foundation

// Shared with the widget extension (target membership: Artura and ArturaWidget).
// Keep this file free of any app-only type.

/// The few fields the widget needs, read from what the app prepared (`WidgetShare`) or from `content.json`.
struct DailyArtwork: Codable, Hashable {
    let id: String
    let title: String
    let artist: String
    let yearLabel: String
    /// A picture of the asset catalog ("art_nuit"), or the name of one saved by the app in `WidgetShare`.
    let image: String
    let teaser: String
}

/// Address carried by the widget: a tap opens the lesson of the artwork it shows (`LessonLink`).
/// iOS gives it to the app directly, the scheme does not need to be declared.
enum WidgetLink {
    static func url(_ id: String) -> URL? {
        var link = URLComponents()
        link.scheme = "artura"
        link.host = "artwork"
        link.path = "/" + id
        return link.url
    }

    static func artwork(in url: URL) -> String? {
        guard url.scheme == "artura", url.host == "artwork" else { return nil }
        let id = url.lastPathComponent
        return id.isEmpty || id == "/" ? nil : id
    }
}

/// Dates of the artwork of the day, on the phone's clock.
enum DailyRule {
    /// Always Gregorian, whatever the calendar chosen on the phone: the dates are those of the online calendar.
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    /// "2026-12-25", as in the Supabase table daily_artworks.
    static func key(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Number of the day (1 = 1 January of year 1), for the rule used without the online calendar.
    /// Counted from the date itself. `ordinality(of: .day, in: .era)` counts elapsed hours instead, and at
    /// midnight it still gives the day before in many time zones (until about 0:50 in Paris in winter).
    static func dayNumber(_ date: Date) -> Int {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let day = utc.date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day)) else { return 0 }
        // 1 January 2001, the reference date, is day 730 486.
        return Int((day.timeIntervalSinceReferenceDate / 86_400).rounded()) + 730_486
    }

    /// The start of today and of the following days.
    static func days(_ count: Int, from date: Date = Date()) -> [Date] {
        let calendar = self.calendar
        let today = calendar.startOfDay(for: date)
        // `startOfDay` again: where the clock changes at midnight, a day can start at 1:00.
        return (0..<count).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }.map(calendar.startOfDay)
    }
}

/// The folder shared by the app and the widget (App Group): the app writes there the artworks of the coming
/// days with their pictures (`WidgetFeed`), the widget only reads.
enum WidgetShare {
    static let group = "group.com.vikstudios.artura"

    /// Nil when the App Group is missing from the signature: the widget then shows the bundled artworks.
    static let folder: URL? = {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else { return nil }
        let url = container.appendingPathComponent("Widget", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    private static var daysURL: URL? { folder?.appendingPathComponent("days.json") }

    /// The artworks prepared by the app, by date ("2026-12-25").
    static func load() -> [String: DailyArtwork] {
        guard let url = daysURL, let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: DailyArtwork].self, from: data)) ?? [:]
    }

    static func save(_ days: [String: DailyArtwork]) {
        guard let url = daysURL, let data = try? JSONEncoder().encode(days) else { return }
        try? data.write(to: url, options: .atomic)
    }

    static func pictureURL(_ name: String) -> URL? { folder?.appendingPathComponent("\(name).jpg") }
}

enum DailyCatalog {
    private struct Bundle_: Decodable { let artworks: [DailyArtwork] }

    /// The artworks bundled with the app: shown until the app has downloaded the catalog once.
    static let artworks: [DailyArtwork] = {
        guard let url = AppLanguage.resource("content", "json"),
              let data = try? Data(contentsOf: url),
              let bundle = try? JSONDecoder().decode(Bundle_.self, from: data) else { return [] }
        return bundle.artworks
    }()

    /// The artwork the app shows that day; for a day the app has not prepared, one of the bundled artworks.
    static func artwork(on date: Date = Date(), prepared: [String: DailyArtwork] = WidgetShare.load()) -> DailyArtwork? {
        if let artwork = prepared[DailyRule.key(date)] { return artwork }
        guard !artworks.isEmpty else { return nil }
        return artworks[DailyRule.dayNumber(date) % artworks.count]
    }
}
