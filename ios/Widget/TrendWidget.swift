import SwiftUI
import WidgetKit

// 위젯 묶음(명세 E-0). kind는 예전 그대로("HotWidget", "BriefingWidget") 둬서 이미 놓인 위젯이 살아 있게 한다.
// 바탕·색 체계·글자 상한은 각 설정 클로저에서 widgetChrome()을 한 번만 붙여 건다(크기 분기 안에서 붙이지 않음).

@main
struct TrendWidgetBundle: WidgetBundle {
    var body: some Widget {
        HotWidget()
        FreshWidget()   // [선택] 새로 나온 소식. 빼려면 이 줄만 지운다(명세 J-1).
        BriefingWidget()
    }
}

struct HotWidget: Widget {
    /// 잠금 화면 원형 '오늘 처음 N'은 [선택] 항목이라 Features.circularWidget으로 켜고 끈다.
    private static var families: [WidgetFamily] {
        var list: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge,
                                    .accessoryRectangular, .accessoryInline]
        if Features.circularWidget {
            list.append(.accessoryCircular)
        }
        return list
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKinds.hot, provider: FeedProvider()) { entry in
            HotWidgetView(entry: entry)
                .widgetChrome()
        }
        .configurationDisplayName("지금 뜨는 기술")
        .description("반응이 큰 기술을 한국어 한 줄로 보여 줘요")
        .supportedFamilies(Self.families)
    }
}

struct FreshWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKinds.fresh, provider: FeedProvider()) { entry in
            FreshWidgetView(entry: entry)
                .widgetChrome()
        }
        .configurationDisplayName("새로 나온 소식")
        .description("GeekNews·Lobsters·공식 발표·릴리스의 새 글을 올라온 순서로 보여 줘요")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge,
                            .accessoryRectangular])
    }
}

struct BriefingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKinds.briefing, provider: BriefingProvider()) { entry in
            BriefingWidgetView(entry: entry)
                .widgetChrome()
        }
        .configurationDisplayName("아침 브리핑")
        .description("매일 아침 정리한 기술 브리핑의 핵심을 보여 줘요")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge,
                            .accessoryRectangular])
    }
}
