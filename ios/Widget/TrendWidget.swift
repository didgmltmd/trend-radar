import SwiftUI
import WidgetKit

struct TrendEntry: TimelineEntry {
    let date: Date
    let snapshot: Snapshot
    let isPlaceholder: Bool
}

struct TrendProvider: TimelineProvider {
    func placeholder(in context: Context) -> TrendEntry {
        TrendEntry(date: Date(), snapshot: .empty, isPlaceholder: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (TrendEntry) -> Void) {
        if context.isPreview, let cached = FeedStore.cached() {
            completion(TrendEntry(date: Date(), snapshot: cached, isPlaceholder: false))
            return
        }
        Task {
            let snap = await FeedStore.load()
            completion(TrendEntry(date: Date(), snapshot: snap, isPlaceholder: false))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TrendEntry>) -> Void) {
        Task {
            let snap = await FeedStore.load()
            // 수집은 세 시간마다지만 위젯은 30분마다 다시 묻는다. 실제 간격은 iOS가 정한다.
            let next = Calendar.current.date(byAdding: .minute, value: snap.failed ? 15 : 30, to: Date())!
            completion(Timeline(entries: [TrendEntry(date: Date(), snapshot: snap, isPlaceholder: false)],
                                policy: .after(next)))
        }
    }
}

@main
struct TrendWidgetBundle: WidgetBundle {
    var body: some Widget {
        HotWidget()
        BriefingWidget()
    }
}

struct HotWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HotWidget", provider: TrendProvider()) { entry in
            HotWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("지금 뜨는 기술")
        .description("GitHub·Hacker News·Hugging Face에서 지금 관심이 몰리는 것과 주제 추세")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
    }
}

struct BriefingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BriefingWidget", provider: TrendProvider()) { entry in
            BriefingWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("오늘의 세 줄")
        .description("매일 아침 정리한 기술 브리핑의 핵심 세 줄")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}
