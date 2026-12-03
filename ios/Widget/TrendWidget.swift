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

/// 위젯 배경: 남색 면에 레이더 고리를 오른쪽 위에 아주 옅게. 글자보다 눈에 띄지 않게 둔다.
struct WidgetBackground: View {
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Brand.gradient
            ZStack {
                ForEach([60.0, 110.0, 160.0], id: \.self) { r in
                    Circle().stroke(.white.opacity(0.06), lineWidth: 1).frame(width: r * 2, height: r * 2)
                }
                Circle().fill(Brand.glow.opacity(0.35)).frame(width: 90, height: 90).blur(radius: 40)
            }
            .offset(x: 70, y: -70)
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
                .containerBackground(for: .widget) { WidgetBackground() }
        }
        .configurationDisplayName("지금 뜨는 기술")
        .description("지금 관심이 몰리는 기술과 한 줄 설명")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge,
                            .accessoryRectangular, .accessoryInline])
    }
}

struct BriefingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BriefingWidget", provider: TrendProvider()) { entry in
            BriefingWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetBackground() }
        }
        .configurationDisplayName("오늘의 세 줄")
        .description("매일 아침 정리한 기술 브리핑의 핵심 세 줄")
        .supportedFamilies([.systemMedium, .systemLarge, .systemExtraLarge])
    }
}
