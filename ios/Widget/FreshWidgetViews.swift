import SwiftUI
import WidgetKit

// 새로 나온 소식 위젯[선택](명세 E-2, E-5).
// 목록은 fresh + releases를 올라온 시각 최신순으로. 주제·설명 유무로 거르지 않는다.
// 주 문장은 설명이 있으면 한국어 한 줄, 없으면 원문 제목(ItemText.main).

struct FreshWidgetView: View {
    let entry: FeedEntry
    @Environment(\.widgetFamily) private var family

    init(entry: FeedEntry) {
        self.entry = entry
    }

    private var snap: Snapshot { entry.snapshot }
    private var items: [TrendItem] { snap.freshAndReleases }
    private var freshness: Freshness { Freshness(snapshot: snap, loading: false, now: entry.date) }

    var body: some View {
        content
            .redacted(reason: entry.isPlaceholder ? RedactionReasons.placeholder : RedactionReasons())
    }

    @ViewBuilder private var content: some View {
        if snap.feed == nil {
            if entry.isPlaceholder {
                WidgetSkeleton(family: family, kind: WidgetKinds.fresh)
            } else {
                WidgetEmptyState(family: family, header: header(short: family == .systemSmall, link: nil),
                                 symbol: nil, rings: true, title: "연결되면 소식을 받아 올게요",
                                 lockTitle: "기술 레이더", lockText: "연결되면 받아 올게요")
                    .widgetURL(DeepLink.refresh)
            }
        } else if items.isEmpty {
            WidgetEmptyState(family: family, header: header(short: family == .systemSmall, link: nil),
                             symbol: nil, rings: false, title: "지금은 올라온 것이 없어요",
                             lockTitle: nil, lockText: "지금은 올라온 것이 없어요")
                .widgetURL(DeepLink.feed(.fresh))
        } else {
            switch family {
            case .systemSmall:
                small
            case .systemMedium:
                medium
            case .systemLarge:
                large
            case .systemExtraLarge:
                extraLarge
            case .accessoryRectangular:
                rectangular
            default:
                medium
            }
        }
    }

    // MARK: 머리 줄

    private func header(short: Bool, link: URL?) -> WidgetHeader {
        WidgetHeader(symbol: "clock",
                     title: short ? "새로 나온" : "새로 나온 소식",
                     trailing: .freshness(freshness, now: entry.date),
                     link: link)
    }

    // MARK: systemSmall: 주 문장 4 → 3 → 2줄, 아래 줄 기호 + 출처 · 시각

    @ViewBuilder private var small: some View {
        if let item = items.first {
            ViewThatFits(in: .vertical) {
                smallLayout(item, lines: 4)
                smallLayout(item, lines: 3)
                smallLayout(item, lines: 2)
            }
            .widgetURL(DeepLink.item(item, list: .fresh, ex: snap.explanation(item)))
        }
    }

    private func smallLayout(_ item: TrendItem, lines: Int) -> some View {
        let ex = snap.explanation(item)
        return VStack(alignment: .leading, spacing: 0) {
            header(short: true, link: nil)
            Text(ItemText.main(item, ex))
                .font(Typo.wMain)
                .foregroundStyle(.primary)
                .lineLimit(lines, reservesSpace: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)
            Spacer(minLength: 6)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                SourceGlyph(source: item.source)
                    .accessibilityHidden(true)
                Text(WidgetBits.sourceAndTime(item, now: entry.date))
                    .font(Typo.wEyebrow)
                    .foregroundStyle(.secondary)
                    .lineLimit(1, reservesSpace: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: systemMedium: 지금 뜨는과 같은 2단, 단 머리 = [기호 출처 · 시각]

    private var medium: some View {
        ViewThatFits(in: .vertical) {
            mediumLayout(lines: 4)
            mediumLayout(lines: 3)
            mediumLayout(lines: 2)
        }
        .widgetURL(DeepLink.feed(.fresh))
    }

    private func mediumLayout(lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header(short: false, link: DeepLink.feed(.fresh))
            HStack(alignment: .top, spacing: 0) {
                column(0, lines: lines)
                WidgetDivider(axis: .vertical)
                    .padding(.horizontal, 8)
                column(1, lines: lines)
            }
            .padding(.top, 8)
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    @ViewBuilder private func column(_ index: Int, lines: Int) -> some View {
        if items.indices.contains(index) {
            columnLink(items[index], lines: lines)
        } else {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: 1)
        }
    }

    private func columnLink(_ item: TrendItem, lines: Int) -> some View {
        let ex = snap.explanation(item)
        return Link(destination: DeepLink.item(item, list: .fresh, ex: ex)) {
            WidgetColumn(item: item, ex: ex, status: snap.status(of: item), eyebrow: .time,
                         now: entry.date, mainLines: lines)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    // MARK: systemLarge: 줄(오른쪽 = 시각) 5 → 4 → 3. 리드 없음(시간 순서라 주인공 줄이 없음)
    // 설명 있는 줄 머리는 [기호 이름(.primary) · 상태 | 시각]. 시각 자리도 .row 높이를 예약해 줄이 50.75로 지금 뜨는과 같다.

    private var large: some View {
        ViewThatFits(in: .vertical) {
            largeLayout(count: 5)
            largeLayout(count: 4)
            largeLayout(count: 3)
        }
        .widgetURL(DeepLink.feed(.fresh))
    }

    private func largeLayout(count: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header(short: false, link: DeepLink.feed(.fresh))
            WidgetRowList(items: Array(items.prefix(count)), snapshot: snap, list: .fresh,
                          trailing: .time, now: entry.date)
                .padding(.top, 8)
        }
    }

    // MARK: systemExtraLarge: 두 단에 5개씩 → 4개씩 → 3개씩

    private var extraLarge: some View {
        ViewThatFits(in: .vertical) {
            extraLargeLayout(perColumn: 5)
            extraLargeLayout(perColumn: 4)
            extraLargeLayout(perColumn: 3)
        }
        .widgetURL(DeepLink.feed(.fresh))
    }

    private func extraLargeLayout(perColumn: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header(short: false, link: DeepLink.feed(.fresh))
            WidgetRowColumns(items: items, snapshot: snap, list: .fresh, trailing: .time,
                             now: entry.date, perColumn: perColumn)
                .padding(.top, 8)
        }
    }

    // MARK: 잠금 화면 직사각형: clock + 출처 · 시각 1줄 / 주 문장 3 → 2줄

    @ViewBuilder private var rectangular: some View {
        if let item = items.first {
            ViewThatFits(in: .vertical) {
                rectLayout(item, lines: 3)
                rectLayout(item, lines: 2)
            }
            .widgetURL(DeepLink.item(item, list: .fresh, ex: snap.explanation(item)))
        }
    }

    private func rectLayout(_ item: TrendItem, lines: Int) -> some View {
        let ex = snap.explanation(item)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Image(systemName: "clock")
                Text(WidgetBits.sourceAndTime(item, now: entry.date))
                    .lineLimit(1, reservesSpace: true)
                if freshness.isWarning {
                    Image(systemName: "exclamationmark.circle")
                }
            }
            .font(Typo.wEyebrow)
            .widgetAccentable()
            Text(ItemText.main(item, ex))
                .font(.footnote)
                .lineLimit(lines, reservesSpace: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
