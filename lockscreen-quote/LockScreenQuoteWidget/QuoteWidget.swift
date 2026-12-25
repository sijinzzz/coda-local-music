import WidgetKit
import SwiftUI

/// The sentence is hardcoded: no App Groups, no shared data,
/// no settings screen. The widget never needs a refresh.
struct QuoteEntry: TimelineEntry {
    let date: Date
}

struct QuoteProvider: TimelineProvider {
    func placeholder(in context: Context) -> QuoteEntry {
        QuoteEntry(date: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (QuoteEntry) -> Void) {
        completion(QuoteEntry(date: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<QuoteEntry>) -> Void) {
        let entry = QuoteEntry(date: Date())
        completion(Timeline(entries: [entry], policy: .never))
    }
}

struct QuoteWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    var entry: QuoteEntry

    private var dateText: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 EEEE"
        return formatter.string(from: entry.date)
    }

    var body: some View {
        switch family {
        case .accessoryInline:
            // Inline widgets render a single line of system-styled text.
            Text("何时忘却营营")
        case .accessoryRectangular:
            Text("何时忘却营营")
                .font(.system(size: 22, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        case .systemSmall:
            VStack(alignment: .leading, spacing: 6) {
                Text("何时忘却营营")
                    .font(.system(size: 24, weight: .semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text(dateText)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        case .systemMedium:
            VStack(alignment: .leading, spacing: 8) {
                Text("何时忘却营营")
                    .font(.system(size: 32, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(dateText)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        default:
            Text("何时忘却营营")
                .font(.system(size: 20, weight: .medium))
                .lineLimit(1)
        }
    }
}

struct QuoteWidget: Widget {
    let kind: String = "LockScreenQuoteWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: QuoteProvider()) { entry in
            QuoteWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("锁屏一句")
        .description("在桌面或锁屏上显示“何时忘却营营”。")
        .supportedFamilies([.accessoryRectangular, .accessoryInline, .systemSmall, .systemMedium])
    }
}

@main
struct QuoteWidgetBundle: WidgetBundle {
    var body: some Widget {
        QuoteWidget()
        PoemWidget()
    }
}
