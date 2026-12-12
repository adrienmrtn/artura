import WidgetKit
import SwiftUI

// The "Artwork of the day" widget. Its views live in Artura/Widget (shared with the app,
// which previews them); the artworks come from the same content.json as the app.

struct DailyEntry: TimelineEntry {
    let date: Date
    let artwork: DailyArtwork?
    /// The widget is part of Artura Pro: false shows the padlock instead of the artwork.
    var unlocked: Bool = ProShared.isPro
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
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        var entries = [DailyEntry(date: Date(), artwork: DailyCatalog.artwork())]
        for offset in 1...3 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            entries.append(DailyEntry(date: day, artwork: DailyCatalog.artwork(on: day)))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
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
        if entry.unlocked {
            DailyWidgetContent(artwork: entry.artwork, style: style)
                .containerBackground(for: .widget) {
                    DailyWidgetBackground(artwork: entry.artwork, style: style)
                }
        } else {
            LockedWidgetContent(compact: family == .systemSmall || family == .accessoryRectangular,
                                lockScreen: family == .accessoryRectangular)
                .containerBackground(for: .widget) {
                    if family == .accessoryRectangular { Color.clear } else { Color.white }
                }
        }
    }
}

/// Shown to those without Artura Pro: a padlock, and where to unlock the widget.
struct LockedWidgetContent: View {
    let compact: Bool
    let lockScreen: Bool
    private let ink = Color(red: 0x2D / 255, green: 0x2C / 255, blue: 0x2B / 255)
    private let muted = Color(red: 0x5C / 255, green: 0x57 / 255, blue: 0x53 / 255)
    private let blue = Color(red: 0x00 / 255, green: 0x61 / 255, blue: 0xEF / 255)

    var body: some View {
        if lockScreen {
            HStack(spacing: 6) {
                Image(systemName: "lock.fill").font(.system(size: 13, weight: .bold))
                Text(L("Unlock with Artura Pro")).font(.system(size: 13, weight: .semibold)).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(spacing: 8) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(blue))
                Text(L("Unlock with Artura Pro"))
                    .font(.system(size: compact ? 13 : 16, weight: .bold))
                    .foregroundStyle(ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                if !compact {
                    Text(L("Open Artura to unlock the artwork of the day."))
                        .font(.system(size: 13))
                        .foregroundStyle(muted)
                        .lineLimit(2)
                }
            }
            .multilineTextAlignment(.center)
            .padding(14)
        }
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
