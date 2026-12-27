import WidgetKit
import SwiftUI

// The "Artwork of the day" widget. Its views live in Artura/Widget (shared with the app,
// which previews them). The app prepares the artworks of the coming days (`WidgetFeed`); until it has been
// opened once, they come from the bundled content.json.

struct DailyEntry: TimelineEntry {
    let date: Date
    let artwork: DailyArtwork?
}

struct DailyProvider: TimelineProvider {
    func placeholder(in context: Context) -> DailyEntry {
        DailyEntry(date: Date(), artwork: DailyCatalog.artwork())
    }

    func getSnapshot(in context: Context, completion: @escaping (DailyEntry) -> Void) {
        completion(DailyEntry(date: Date(), artwork: DailyCatalog.artwork()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DailyEntry>) -> Void) {
        // Today, then one entry at each of the next midnights: the artwork changes with the day.
        // A new timeline is asked for every day; the entries of the week are there in case iOS makes it wait.
        let now = Date()
        let days = DailyRule.days(7, from: now)
        let prepared = WidgetShare.load()
        var entries = [DailyEntry(date: now, artwork: DailyCatalog.artwork(on: now, prepared: prepared))]
        for day in days.dropFirst() {
            entries.append(DailyEntry(date: day, artwork: DailyCatalog.artwork(on: day, prepared: prepared)))
        }
        completion(Timeline(entries: entries, policy: days.count > 1 ? .after(days[1]) : .atEnd))
    }
}

struct DailyEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DailyEntry

    private var style: DailyWidgetStyle {
        switch family {
        case .systemSmall: return .small
        case .systemLarge: return .large
        case .accessoryRectangular: return .lockScreen
        default: return .medium
        }
    }

    var body: some View {
        DailyWidgetContent(artwork: entry.artwork, style: style)
            .containerBackground(for: .widget) {
                DailyWidgetBackground(artwork: entry.artwork, style: style)
            }
            .widgetURL(entry.artwork.flatMap { WidgetLink.url($0.id) })
    }
}

struct DailyArtworkWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DailyArtwork", provider: DailyProvider()) { entry in
            DailyEntryView(entry: entry)
        }
        .configurationDisplayName(L("Artwork of the day"))
        .description(L("A new masterpiece on your Home Screen, every day."))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}

@main
struct ArturaWidgetBundle: WidgetBundle {
    var body: some Widget {
        DailyArtworkWidget()
    }
}
