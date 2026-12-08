import SwiftUI
import WidgetKit

// 지금 뜨는 기술 위젯(명세 E-1, E-4, E-5).
// 줄 순서는 서버 순서 그대로(앱 목록과 같음). 돌려 보이기는 small·잠금 화면 직사각형·한 줄만.
// 크기마다 ViewThatFits 사다리를 풍성한 변형부터 두고, 마지막 변형이 가장 작다.

struct HotWidgetView: View {
    let entry: FeedEntry
    @Environment(\.widgetFamily) private var family

    init(entry: FeedEntry) {
        self.entry = entry
    }

    private var snap: Snapshot { entry.snapshot }
    private var hot: [TrendItem] { snap.list(.hot) }
    private var freshness: Freshness { Freshness(snapshot: snap, loading: false, now: entry.date) }

    var body: some View {
        content
            .redacted(reason: entry.isPlaceholder ? RedactionReasons.placeholder : RedactionReasons())
    }

    @ViewBuilder private var content: some View {
        if snap.feed == nil {
            if entry.isPlaceholder {
                WidgetSkeleton(family: family, kind: WidgetKinds.hot)
            } else {
                WidgetEmptyState(family: family, header: header(short: family == .systemSmall, link: nil),
                                 symbol: nil, rings: true, title: "연결되면 소식을 받아 올게요",
                                 lockTitle: "기술 레이더", lockText: "연결되면 받아 올게요")
                    .widgetURL(DeepLink.refresh)
            }
        } else if hot.isEmpty && family != .accessoryCircular {
            WidgetEmptyState(family: family, header: header(short: family == .systemSmall, link: nil),
                             symbol: nil, rings: false, title: "지금 뜨는 기술이 없어요",
                             lockTitle: nil, lockText: "지금 뜨는 기술이 없어요")
                .widgetURL(DeepLink.feed(.hot))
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
            case .accessoryInline:
                inline
            case .accessoryCircular:
                circular
            default:
                medium
            }
        }
    }

    // MARK: 머리 줄

    private func header(short: Bool, link: URL?) -> WidgetHeader {
        WidgetHeader(symbol: "dot.radiowaves.left.and.right",
                     title: short ? "지금 뜨는" : "지금 뜨는 기술",
                     trailing: .freshness(freshness, now: entry.date),
                     link: link)
    }

    // MARK: 돌려 보이기 항목

    /// 설명 있는 hot 상위 4개(없으면 상위 4개) 중 이 엔트리 차례의 항목
    private var rotated: TrendItem? {
        let candidates = TimelinePlan.rotationCandidates(snap)
        guard !candidates.isEmpty else { return nil }
        let count = candidates.count
        let index = ((entry.rotation % count) + count) % count
        return candidates[index]
    }

    // MARK: systemSmall: S4 → S3 → S2 (한국어 줄 수)
    // 머리 15 / 6 / 한국어 4줄(65) / Spacer(최소 4) / [기호 이름] 13.75 / 지표(.row 높이 예약) 16.25 = S4 약 120(126 안).

    @ViewBuilder private var small: some View {
        if let item = rotated {
            ViewThatFits(in: .vertical) {
                smallLayout(item, lines: 4)
                smallLayout(item, lines: 3)
                smallLayout(item, lines: 2)
            }
            .widgetURL(DeepLink.item(item, list: .hot, ex: snap.explanation(item)))
        }
    }

    /// 아래 두 줄: [기호] 이름(.primary, 설명이 없으면 출처 이름 .secondary) / 지표(13 semibold).
    /// 지표가 없으면 시각, 둘 다 없으면 빈 줄로 높이를 지킨다(WidgetRowEnd .row).
    private func smallLayout(_ item: TrendItem, lines: Int) -> some View {
        let ex = snap.explanation(item)
        let explained = ItemText.isExplained(ex)
        return VStack(alignment: .leading, spacing: 0) {
            header(short: true, link: nil)
            Text(ItemText.main(item, ex))
                .font(Typo.wMain)
                .foregroundStyle(.primary)
                .lineLimit(lines, reservesSpace: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 6)
            Spacer(minLength: 4)
            WidgetEyebrow(source: item.source,
                          name: explained ? ItemText.name(item, ex) : nil,
                          parts: explained ? [] : [WidgetBits.sourceLabel(item)],
                          status: nil)
            WidgetRowEnd(item: item, trailing: .metric, now: entry.date, size: .row)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: systemMedium: 2단, M4 → M3 → M2

    private var medium: some View {
        ViewThatFits(in: .vertical) {
            mediumLayout(lines: 4)
            mediumLayout(lines: 3)
            mediumLayout(lines: 2)
        }
        .widgetURL(DeepLink.feed(.hot))
    }

    private func mediumLayout(lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header(short: false, link: DeepLink.feed(.hot))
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
        if hot.indices.contains(index) {
            columnLink(hot[index], lines: lines)
        } else {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: 1)
        }
    }

    private func columnLink(_ item: TrendItem, lines: Int) -> some View {
        let ex = snap.explanation(item)
        return Link(destination: DeepLink.item(item, list: .hot, ex: ex)) {
            WidgetColumn(item: item, ex: ex, status: snap.status(of: item), eyebrow: .metric,
                         now: entry.date, mainLines: lines)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    // MARK: systemLarge: 같은 모양의 줄 L5 → L4 → L3 (리드 카드·주제 띠 없음)
    // 머리 15 + 8 / 줄 50.75(머리 16.25 + 2 + 2줄 32.5) × 5 / 사이 11 × 4 = L5 약 320.75(아이폰 15의 322와 약 1pt 경계).
    // 줄 머리가 .row 높이를 늘 예약하므로 데이터와 상관없이 기기마다 한쪽(L5 또는 L4)으로 고정된다.

    private var large: some View {
        ViewThatFits(in: .vertical) {
            largeLayout(count: 5)
            largeLayout(count: 4)
            largeLayout(count: 3)
        }
        .widgetURL(DeepLink.feed(.hot))
    }

    private func largeLayout(count: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header(short: false, link: DeepLink.feed(.hot))
            WidgetRowList(items: Array(hot.prefix(count)), snapshot: snap, list: .hot,
                          trailing: .metric, now: entry.date)
                .padding(.top, 8)
        }
    }

    // MARK: systemExtraLarge: 왼쪽 52% 특집 카드(F4→F1), 오른쪽 48% 줄(R5→R3)

    private var extraLarge: some View {
        VStack(alignment: .leading, spacing: 0) {
            header(short: false, link: DeepLink.feed(.hot))
            GeometryReader { proxy in
                extraLargeBody(width: proxy.size.width)
            }
            .padding(.top, 8)
        }
        .widgetURL(DeepLink.feed(.hot))
    }

    /// 특집: 설명에 whyGood과 vsBefore가 모두 있는 첫 항목. 없으면 설명 있는 첫 항목.
    private var featured: (item: TrendItem, ex: Explanation)? {
        var explained: [(item: TrendItem, ex: Explanation)] = []
        for item in hot {
            if let ex = snap.explanation(item), ItemText.isExplained(ex) {
                explained.append((item: item, ex: ex))
            }
        }
        let full = explained.first { Clean.text($0.ex.whyGood) != nil && Clean.text($0.ex.vsBefore) != nil }
        return full ?? explained.first
    }

    private func extraLargeBody(width: CGFloat) -> some View {
        let inner = max(width - 16, 0)
        let pick = featured
        return Group {
            if let pick {
                HStack(alignment: .top, spacing: 16) {
                    featureLink(pick.item, ex: pick.ex)
                        .frame(width: inner * 0.52, alignment: .topLeading)
                    rowsLadder(hot.filter { $0.id != pick.item.id })
                        .frame(width: inner * 0.48, alignment: .topLeading)
                }
            } else {
                ViewThatFits(in: .vertical) {
                    WidgetRowColumns(items: hot, snapshot: snap, list: .hot, trailing: .metric,
                                     now: entry.date, perColumn: 5)
                    WidgetRowColumns(items: hot, snapshot: snap, list: .hot, trailing: .metric,
                                     now: entry.date, perColumn: 4)
                    WidgetRowColumns(items: hot, snapshot: snap, list: .hot, trailing: .metric,
                                     now: entry.date, perColumn: 3)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func featureLink(_ item: TrendItem, ex: Explanation) -> some View {
        let status = snap.status(of: item)
        return Link(destination: DeepLink.item(item, list: .hot, ex: ex)) {
            ViewThatFits(in: .vertical) {
                WidgetFeature(item: item, ex: ex, status: status, slotLines: 4, slots: 2)
                WidgetFeature(item: item, ex: ex, status: status, slotLines: 3, slots: 2)
                WidgetFeature(item: item, ex: ex, status: status, slotLines: 2, slots: 2)
                WidgetFeature(item: item, ex: ex, status: status, slotLines: 3, slots: 1)
            }
        }
    }

    private func rowsLadder(_ items: [TrendItem]) -> some View {
        ViewThatFits(in: .vertical) {
            WidgetRowList(items: Array(items.prefix(5)), snapshot: snap, list: .hot,
                          trailing: .metric, now: entry.date)
            WidgetRowList(items: Array(items.prefix(4)), snapshot: snap, list: .hot,
                          trailing: .metric, now: entry.date)
            WidgetRowList(items: Array(items.prefix(3)), snapshot: snap, list: .hot,
                          trailing: .metric, now: entry.date)
        }
    }

    // MARK: 잠금 화면 직사각형: 이름 · 상태 1줄 + 한국어 3줄(→ 2줄)

    @ViewBuilder private var rectangular: some View {
        if let item = rotated {
            ViewThatFits(in: .vertical) {
                rectLayout(item, lines: 3)
                rectLayout(item, lines: 2)
            }
            .widgetURL(DeepLink.item(item, list: .hot, ex: snap.explanation(item)))
        }
    }

    private func rectLayout(_ item: TrendItem, lines: Int) -> some View {
        let ex = snap.explanation(item)
        let label = WidgetBits.label(item, ex)
        let withStatus = snap.status(of: item).map { label + " · " + $0.text } ?? label
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                ViewThatFits(in: .horizontal) {
                    Text(withStatus)
                        .lineLimit(1, reservesSpace: true)
                    Text(label)
                        .lineLimit(1, reservesSpace: true)
                }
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

    // MARK: 잠금 화면 한 줄: 이름 · 한국어 한 줄(시스템이 끝을 자름)

    @ViewBuilder private var inline: some View {
        if let item = rotated {
            Label {
                Text(inlineText(item))
                    .lineLimit(1, reservesSpace: true)
            } icon: {
                Image(systemName: "dot.radiowaves.left.and.right")
            }
            .widgetURL(DeepLink.item(item, list: .hot, ex: snap.explanation(item)))
        }
    }

    private func inlineText(_ item: TrendItem) -> String {
        let ex = snap.explanation(item)
        return WidgetBits.label(item, ex) + " · " + ItemText.main(item, ex)
    }

    // MARK: 잠금 화면 원형[선택]: 오늘 처음 N(앱 '오늘 처음' 칩과 같은 개수)

    private var newCount: Int {
        hot.filter { $0.isNew == true }.count
    }

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Text(String(newCount))
                    .font(.title2.weight(.semibold).monospacedDigit())
                    .lineLimit(1, reservesSpace: true)
                    .contentTransition(.numericText())
                    .widgetAccentable()
                Text("오늘 처음")
                    .font(.caption2)
                    .lineLimit(1, reservesSpace: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(circularSpoken))
        .widgetURL(DeepLink.feed(.hot, onlyNew: true))
    }

    private var circularSpoken: String {
        "오늘 처음 잡힌 기술 \(newCount)개"
    }
}

// MARK: - XL 특집 카드

/// 머리 줄(기호 출처 · 상태 | 지표) / 6 / 이름 1줄 / 4 / 한국어 한 줄 2줄 / 12 / 칸 / 10 / 칸.
/// 반응 칸(whyHot, 카드의 "왜 지금 뜨나요")은 넣지 않는다(설명 때 숫자와 머리 줄 지표가 부딪힘).
/// 빈 칸 대체: whyGood 없으면 what, vsBefore 없으면 useCases 첫 항목 하나.
struct WidgetFeature: View {
    private let item: TrendItem
    private let ex: Explanation
    private let status: ItemStatus?
    private let slotLines: Int
    private let slots: Int

    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.colorScheme) private var colorScheme

    init(item: TrendItem, ex: Explanation, status: ItemStatus?, slotLines: Int, slots: Int) {
        self.item = item
        self.ex = ex
        self.status = status
        self.slotLines = slotLines
        self.slots = slots
    }

    private var tone: WidgetTone {
        WidgetTone(mode: renderingMode, showsBackground: showsBackground, scheme: colorScheme)
    }

    private struct Slot {
        let title: String
        let text: String
    }

    private var slotList: [Slot] {
        var result: [Slot] = []
        if let why = Clean.text(ex.whyGood) {
            result.append(Slot(title: "왜 좋은가요", text: why))
        } else if let what = Clean.text(ex.what) {
            result.append(Slot(title: "무엇인가요", text: what))
        }
        let firstUse = (ex.useCases ?? []).compactMap({ Clean.text($0) }).first
        if let better = Clean.text(ex.vsBefore) {
            result.append(Slot(title: "전보다 무엇이 나은가요", text: better))
        } else if let use = firstUse {
            result.append(Slot(title: "어디에 쓰나요", text: use))
        }
        return Array(result.prefix(max(slots, 0)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                ViewThatFits(in: .horizontal) {
                    WidgetEyebrow(source: item.source, parts: [WidgetBits.sourceLabel(item)], status: status)
                    WidgetEyebrow(source: item.source, parts: [WidgetBits.sourceLabel(item)], status: nil)
                }
                Spacer(minLength: 0)
                if let metric = MetricText.short(item) {
                    WidgetMetric(parts: metric)
                        .layoutPriority(1)
                }
            }
            Text(ItemText.name(item, ex))
                .font(Typo.wFeatureName)
                .foregroundStyle(.primary)
                .lineLimit(1, reservesSpace: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 6)
            Text(ItemText.main(item, ex))
                .font(Typo.wLede)
                .foregroundStyle(.primary)
                .lineLimit(2, reservesSpace: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
            ForEach(0..<slotList.count, id: \.self) { i in
                slotView(slotList[i])
                    .padding(.top, i == 0 ? 12 : 10)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            cardShape
        }
        .accessibilityElement(children: .combine)
    }

    private func slotView(_ slot: Slot) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(slot.title)
                .font(Typo.wEyebrow)
                .foregroundStyle(.secondary)
                .lineLimit(1, reservesSpace: true)
            Text(slot.text)
                .font(Typo.wSlotBody)
                .foregroundStyle(.primary)
                .lineLimit(slotLines, reservesSpace: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// fullColor는 흰 6% 면, accented·바탕 없음은 0.5pt 테두리
    @ViewBuilder private var cardShape: some View {
        if tone.usesCardFill {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(tone.cardFill)
        } else {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(tone.cardBorder, lineWidth: 0.5)
        }
    }
}
