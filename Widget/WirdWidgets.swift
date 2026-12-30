import SwiftUI
import WidgetKit

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> WirdEntry { WirdEntry(date: Date(), saved: Self.sample) }

    func getSnapshot(in context: Context, completion: @escaping (WirdEntry) -> Void) {
        let s = WidgetBridge.snapshot()
        completion(WirdEntry(date: Date(), saved: context.isPreview && s.open.isEmpty ? Self.sample : s))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WirdEntry>) -> Void) {
        let saved = WidgetBridge.snapshot(), now = Date()
        completion(Timeline(entries: Self.dates(saved, now).map { WirdEntry(date: $0, saved: saved) }, policy: .atEnd))
    }

    /// When the picture has to change: tiles filling, a reminder falling due, and each new hour's dhikr.
    static func dates(_ saved: Saved, _ now: Date) -> [Date] {
        var out: Set<Date> = [now]
        let hour = Day.calendar.dateInterval(of: .hour, for: now)!.end
        for h in 0..<12 { out.insert(hour.addingTimeInterval(Double(h) * 3600)) }
        let horizon = hour.addingTimeInterval(11 * 3600)
        for due in saved.open.compactMap(\.due) where due > now && due < horizon { out.insert(due) }
        if let s = saved.session, s.pausedAt == nil {
            let step = s.length > 0 ? max(30, s.length / 48) : 60
            let end = s.length > 0 ? s.end : now.addingTimeInterval(3600)
            var t = now.addingTimeInterval(step)
            while t < end { out.insert(t); t += step }
            if end > now { out.insert(end) }
        }
        return out.sorted()
    }

    static let sample: Saved = {
        var s = Saved()
        s.tasks = ["Plan the week", "Read for 20 minutes", "اتصل بالعائلة"].map { TaskItem(title: $0) }
        return s
    }()
}

struct TasksWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WirdTasks", provider: Provider()) { entry in
            Sized { TasksWidgetView(entry: entry, family: $0) }
                .containerBackground(for: .widget) { WidgetBackdrop(look: entry.saved.theme) }
        }
        .configurationDisplayName("Tasks and timer")
        .description("Your next tasks and the time left in your session.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct DhikrWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WirdDhikr", provider: Provider()) { entry in
            Sized { DhikrWidgetView(entry: entry, family: $0) }
                .containerBackground(for: .widget) { WidgetBackdrop(look: entry.saved.theme) }
        }
        .configurationDisplayName("Dhikr")
        .description("A new dhikr every hour. Click to count.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct Sized<Content: View>: View {
    @Environment(\.widgetFamily) private var family
    @ViewBuilder var content: (WidgetFamily) -> Content
    var body: some View { content(family) }
}

@main
struct WirdWidgets: WidgetBundle {
    var body: some Widget {
        TasksWidget()
        DhikrWidget()
    }
}
