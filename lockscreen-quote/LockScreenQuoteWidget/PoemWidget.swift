import WidgetKit
import SwiftUI

/// Daily poem widget. The poem is picked randomly per date (the day
/// number seeds a deterministic generator), so no App Groups,
/// no shared storage and no network are needed. The timeline
/// pre-builds one entry per midnight for today + the next 7 days.
struct PoemEntry: TimelineEntry {
    let date: Date
    let poem: Poem
}

struct PoemProvider: TimelineProvider {
    func placeholder(in context: Context) -> PoemEntry {
        PoemEntry(date: Date(), poem: PoemStore.poem(for: Date()))
    }

    func getSnapshot(in context: Context, completion: @escaping (PoemEntry) -> Void) {
        completion(PoemEntry(date: Date(), poem: PoemStore.poem(for: Date())))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PoemEntry>) -> Void) {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: Date())
        var entries: [PoemEntry] = []
        for offset in 0..<8 {
            if let day = calendar.date(byAdding: .day, value: offset, to: startOfToday) {
                entries.append(PoemEntry(date: day, poem: PoemStore.poem(for: day)))
            }
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct PoemWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    var entry: PoemEntry

    var body: some View {
        switch family {
        case .accessoryInline:
            // Inline widgets render a single line of system-styled text.
            Text(entry.poem.famous)
                .lineLimit(1)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 3) {
                Text("\(entry.poem.title) · \(entry.poem.author)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(entry.poem.famous)
                    .font(.system(size: 18, weight: .semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
            }
        case .systemSmall:
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.poem.famous)
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
                Spacer()
                HStack {
                    Spacer()
                    Text("\(entry.poem.title) · \(entry.poem.author)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        case .systemMedium:
            VStack(alignment: .leading, spacing: 4) {
                // Long poems (up to 60 lines) are capped at the first 6
                // so the widget never overflows; short poems show in full.
                // Offset ids: some poems repeat a line (e.g. 兰陵王).
                ForEach(Array(entry.poem.lines.prefix(6).enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(size: 15, weight: .medium))
                        .lineLimit(1)
                }
                Spacer()
                HStack {
                    Spacer()
                    Text("\(entry.poem.title) · \(entry.poem.author)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        case .systemLarge:
            VStack(alignment: .leading, spacing: 6) {
                // Capped at the first 12 lines for the same reason.
                ForEach(Array(entry.poem.lines.prefix(12).enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(size: 16, weight: .medium))
                        .lineLimit(1)
                }
                Text(entry.poem.famous)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                Spacer()
                HStack {
                    Spacer()
                    Text("\(entry.poem.title) · \(entry.poem.author)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        default:
            Text(entry.poem.famous)
                .lineLimit(2)
        }
    }
}

struct PoemWidget: Widget {
    let kind: String = "DailyPoemWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PoemProvider()) { entry in
            PoemWidgetEntryView(entry: entry)
                .widgetURL(URL(string: "lockscreenquote://poem"))
        }
        .configurationDisplayName("每日诗词")
        .description("每天一首唐诗或宋词，放在桌面上。")
        .supportedFamilies([.accessoryRectangular, .accessoryInline, .systemSmall, .systemMedium, .systemLarge])
    }
}
