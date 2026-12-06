// The widget extension's entry (S-064), built by build.sh with Sources/Keystone/Widget/WidgetViews.swift and
// Sources/KeystoneKit/WidgetData.swift into Keystone.app/Contents/PlugIns/KeystoneWidget.appex. Sandboxed: it may only
// read the summary Keystone writes next to its database.

import SwiftUI
import WidgetKit

struct KeystoneEntry: TimelineEntry {
    let date: Date
    let data: WidgetData?
}

enum SummaryFile {
    /// The real home folder: inside its sandbox the widget's own home is a container elsewhere.
    static var url: URL {
        let home = getpwuid(getuid()).flatMap { String(validatingCString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return WidgetDates.file(home: home)
    }

    static func load() -> WidgetData? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WidgetData.self, from: data)
    }
}

struct KeystoneProvider: TimelineProvider {
    func placeholder(in context: Context) -> KeystoneEntry { KeystoneEntry(date: .now, data: .sample) }

    func getSnapshot(in context: Context, completion: @escaping (KeystoneEntry) -> Void) {
        completion(KeystoneEntry(date: .now, data: SummaryFile.load() ?? (context.isPreview ? .sample : nil)))
    }

    /// Read again every 15 minutes, and at midnight so Today and Overdue move on.
    func getTimeline(in context: Context, completion: @escaping (Timeline<KeystoneEntry>) -> Void) {
        let now = Date.now
        let data = SummaryFile.load()
        let midnight = Calendar.current.startOfDay(for: now.addingTimeInterval(86_400))
        completion(Timeline(entries: [KeystoneEntry(date: now, data: data), KeystoneEntry(date: midnight, data: data)],
                            policy: .after(now.addingTimeInterval(15 * 60))))
    }
}

struct KeystoneEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KeystoneEntry

    var body: some View {
        KeystoneWidgetView(data: entry.data, now: entry.date, family: family)
            .containerBackground(.fill.tertiary, for: .widget)
    }
}

struct KeystoneOverviewWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "KeystoneOverview", provider: KeystoneProvider()) { entry in
            KeystoneEntryView(entry: entry)
        }
        .configurationDisplayName("Keystone")
        .description("Open tasks, bills to pay and the next appointments.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct KeystoneWidgets: WidgetBundle {
    var body: some Widget {
        KeystoneOverviewWidget()
    }
}
