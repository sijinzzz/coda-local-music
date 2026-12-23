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
        .description("在锁屏上显示“何时忘却营营”。")
        .supportedFamilies([.accessoryRectangular, .accessoryInline])
    }
}

@main
struct QuoteWidgetBundle: WidgetBundle {
    var body: some Widget {
        QuoteWidget()
        PoemWidget()
    }
}
