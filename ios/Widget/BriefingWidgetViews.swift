import SwiftUI
import WidgetKit

// 아침 브리핑 위젯(명세 E-3, E-4, E-5, 가독성 명세 3-2).
// 줄 글은 BriefingText.widgetLine: headlineShort, 없으면 첫 문장을 자르기만 하고 괄호를 유지한다. 지어내지 않는다.
// large는 보이는 핵심 줄마다 headlineShort가 있으면 2줄 예약으로 줄이고, 남는 자리에 써 볼 것 3개(이름 + 한 줄 요약)를 둔다.
// 지난 날짜 브리핑은 빈 상태가 아니다. 내용을 그대로 두고 머리 날짜만 "어제"/"12월 5일"(중립색)로 바뀐다.
// 크기마다 ViewThatFits 사다리를 풍성한 변형부터 두고, 마지막 변형이 가장 작다.

struct BriefingWidgetView: View {
    let entry: BriefingEntry
    @Environment(\.widgetFamily) private var family

    init(entry: BriefingEntry) {
        self.entry = entry
    }

    private var snap: Snapshot { entry.snapshot }
    private var day: BriefingDay { TimeText.dayLabel(snap.briefing?.date, now: entry.date) }

    /// small의 첫 리드 글꼴(wMain.semibold)
    private static let smallLedeFont: Font = Typo.wMain.weight(.semibold)
    /// 써 볼 것 이름 글꼴(wMain.semibold). 요약은 wSlotBody .secondary(가독성 명세 3-2)
    private static let pickNameFont: Font = Typo.wMain.weight(.semibold)

    var body: some View {
        content
            .redacted(reason: entry.isPlaceholder ? RedactionReasons.placeholder : RedactionReasons())
    }

    @ViewBuilder private var content: some View {
        if let briefing = snap.briefing, !briefing.headline.isEmpty {
            switch family {
            case .systemSmall:
                small(briefing)
            case .systemMedium:
                medium(briefing)
            case .systemLarge:
                large(briefing)
            case .systemExtraLarge:
                extraLarge(briefing)
            case .accessoryRectangular:
                rectangular(briefing)
            default:
                medium(briefing)
            }
        } else if entry.isPlaceholder {
            WidgetSkeleton(family: family, kind: WidgetKinds.briefing)
        } else if snap.briefing != nil || snap.briefingFailure == .notFound {
            WidgetEmptyState(family: family, header: header(short: family == .systemSmall, link: nil),
                             symbol: "sunrise", rings: false, title: "아직 올라온 브리핑이 없어요",
                             lockTitle: nil, lockText: "아직 올라온 브리핑이 없어요")
                .widgetURL(DeepLink.briefing())
        } else {
            WidgetEmptyState(family: family, header: header(short: family == .systemSmall, link: nil),
                             symbol: nil, rings: true, title: "연결되면 소식을 받아 올게요",
                             lockTitle: "기술 레이더", lockText: "연결되면 받아 올게요")
                .widgetURL(DeepLink.refresh)
        }
    }

    // MARK: 머리 줄

    private func header(short: Bool, link: URL?) -> WidgetHeader {
        WidgetHeader(symbol: "sunrise",
                     title: short ? "브리핑" : "아침 브리핑",
                     trailing: .day(day),
                     link: link)
    }

    /// 보여 줄 핵심 줄 수(최대 3)
    private func headlineCount(_ b: Briefing) -> Int {
        min(b.headline.count, 3)
    }

    /// 핵심 줄 하나. 누르면 브리핑 탭의 그 줄(today?h=i).
    private func headlineLink(_ b: Briefing, _ index: Int, lines: Int, font: Font,
                              rest: String? = nil, restLines: Int = 0) -> some View {
        Link(destination: DeepLink.briefing(headline: index)) {
            BriefingLine(index: index, text: BriefingText.widgetLine(b, index), lines: lines, font: font,
                         rest: rest, restLines: restLines)
        }
    }

    /// "외 2개"(보여 주지 않은 핵심 줄 수). 0이면 없음.
    @ViewBuilder private func moreText(_ count: Int) -> some View {
        if count > 0 {
            Text("외 " + String(count) + "개")
                .font(Typo.wEyebrow)
                .foregroundStyle(.secondary)
                .lineLimit(1, reservesSpace: true)
        }
    }

    /// 구역 이름(써 볼 것). 색은 보조, 틴트에서는 강조 묶음.
    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .font(Typo.wEyebrow)
            .foregroundStyle(.secondary)
            .lineLimit(1, reservesSpace: true)
            .widgetAccentable()
    }

    /// 써 볼 것 항목 하나(large·extraLarge 공용, 가독성 명세 3-2): 이름 wMain.semibold .primary 1줄 / 2 /
    /// 요약 wSlotBody .secondary summaryLines줄. 줄 수를 예약해 이름·요약 길이와 상관없이 높이가 같다.
    /// 누르면 그 항목의 기술 카드(today?pick=i).
    private func pickLink(_ b: Briefing, _ index: Int, summaryLines: Int) -> some View {
        let pick = b.tryNow[index]
        return Link(destination: DeepLink.briefing(pick: index)) {
            VStack(alignment: .leading, spacing: 2) {
                Text(pick.name)
                    .font(Self.pickNameFont)
                    .foregroundStyle(.primary)
                    .lineLimit(1, reservesSpace: true)
                Text(pick.summary)
                    .font(Typo.wSlotBody)
                    .foregroundStyle(.secondary)
                    .lineLimit(summaryLines, reservesSpace: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: systemSmall: B-S4 → S3 → S2

    private func small(_ b: Briefing) -> some View {
        ViewThatFits(in: .vertical) {
            smallLayout(b, lines: 4)
            smallLayout(b, lines: 3)
            smallLayout(b, lines: 2)
        }
        .widgetURL(DeepLink.briefing(headline: 0))
    }

    private func smallLayout(_ b: Briefing, lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header(short: true, link: nil)
            BriefingLine(index: 0, text: BriefingText.widgetLine(b, 0), lines: lines, font: Self.smallLedeFont)
                .padding(.top, 6)
            Spacer(minLength: 4)
            moreText(b.headline.count - 1)
        }
    }

    // MARK: systemMedium: BM3 → BM2F → BM2 → BM1

    private func medium(_ b: Briefing) -> some View {
        ViewThatFits(in: .vertical) {
            mediumLayout(b, count: 3, lines: 2, showsMore: false)
            mediumLayout(b, count: 2, lines: 2, showsMore: true)
            mediumLayout(b, count: 2, lines: 2, showsMore: false)
            mediumLayout(b, count: 1, lines: 3, showsMore: false)
        }
        .widgetURL(DeepLink.briefing())
    }

    private func mediumLayout(_ b: Briefing, count: Int, lines: Int, showsMore: Bool) -> some View {
        let shown = min(count, headlineCount(b))
        let hidden = b.headline.count - shown
        return VStack(alignment: .leading, spacing: 0) {
            header(short: false, link: DeepLink.briefing())
            VStack(alignment: .leading, spacing: 0) {
                ForEach(0..<shown, id: \.self) { i in
                    if i > 0 {
                        Spacer(minLength: 6)
                    }
                    headlineLink(b, i, lines: lines, font: Typo.wMain)
                }
                if showsMore && hidden > 0 {
                    Spacer(minLength: 4)
                    moreText(hidden)
                }
            }
            .padding(.top, 6)
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    // MARK: systemLarge: (lines, 써 볼 것 3) → (lines, 2) → (lines, 없음) → (2, 없음)

    /// 사다리(가독성 명세 3-2). lines는 largeLines가 데이터 종류로 정한다(2 또는 3).
    /// 써 볼 것이 없으면 앞의 두 단을 건너뛴다. lines가 2면 마지막 두 단은 같은 모양이다.
    @ViewBuilder private func large(_ b: Briefing) -> some View {
        let lines = largeLines(b)
        if b.tryNow.isEmpty {
            ViewThatFits(in: .vertical) {
                largeLayout(b, lines: lines, tryCount: 0)
                largeLayout(b, lines: 2, tryCount: 0)
            }
            .widgetURL(DeepLink.briefing())
        } else {
            ViewThatFits(in: .vertical) {
                largeLayout(b, lines: lines, tryCount: 3)
                largeLayout(b, lines: lines, tryCount: 2)
                largeLayout(b, lines: lines, tryCount: 0)
                largeLayout(b, lines: 2, tryCount: 0)
            }
            .widgetURL(DeepLink.briefing())
        }
    }

    /// 핵심 줄 예약 줄 수: 보이는 줄마다 headlineShort 값이 있으면 2(30자 안팎이라 2줄에 끝난다), 하나라도 없으면 3
    /// (그 줄은 첫 문장으로 돌아가 길어진다). 글 길이가 아니라 데이터 종류로 정하므로 같은 브리핑에서 출렁이지 않는다.
    private func largeLines(_ b: Briefing) -> Int {
        let shorts = b.headlineShort ?? []
        let shown = headlineCount(b)
        let allShort = (0..<shown).allSatisfy { i in shorts.indices.contains(i) && Clean.text(shorts[i]) != nil }
        return allShort ? 2 : 3
    }

    /// 머리 / 8 / 핵심 줄(wLede lines줄 예약, 사이 12) / 10 · 구분선 · 10 / 써 볼 것 tryCount개(0이면 구분선째 없음)
    private func largeLayout(_ b: Briefing, lines: Int, tryCount: Int) -> some View {
        let shown = headlineCount(b)
        return VStack(alignment: .leading, spacing: 0) {
            header(short: false, link: DeepLink.briefing())
            VStack(alignment: .leading, spacing: 0) {
                ForEach(0..<shown, id: \.self) { i in
                    if i > 0 {
                        Spacer(minLength: 12)
                    }
                    headlineLink(b, i, lines: lines, font: Typo.wLede)
                }
                if tryCount > 0 {
                    Spacer(minLength: 10)
                    WidgetDivider()
                    Spacer(minLength: 10)
                    largeTryNow(b, count: tryCount)
                }
            }
            .padding(.top, 8)
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    /// "써 볼 것" / 4 / count개 × [이름 1줄 / 2 / 요약 1줄], 항목 사이 4
    private func largeTryNow(_ b: Briefing, count: Int) -> some View {
        let shown = min(b.tryNow.count, count)
        return VStack(alignment: .leading, spacing: 4) {
            sectionLabel(BriefingSection.tryNow.title)
            ForEach(0..<shown, id: \.self) { i in
                pickLink(b, i, summaryLines: 1)
            }
        }
    }

    // MARK: systemExtraLarge: 왼쪽 55% 핵심(리드+나머지 → 리드만), 오른쪽 45% 써 볼 것(이름 1줄 + 요약 2줄)

    private func extraLarge(_ b: Briefing) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header(short: false, link: DeepLink.briefing())
            GeometryReader { proxy in
                extraLargeBody(b, width: proxy.size.width)
            }
            .padding(.top, 8)
        }
        .widgetURL(DeepLink.briefing())
    }

    private func extraLargeBody(_ b: Briefing, width: CGFloat) -> some View {
        let inner = max(width - 17, 0)
        return Group {
            if b.tryNow.isEmpty {
                extraLargeHeadlines(b)
            } else {
                HStack(alignment: .top, spacing: 0) {
                    extraLargeHeadlines(b)
                        .frame(width: inner * 0.55, alignment: .topLeading)
                    WidgetDivider(axis: .vertical)
                        .padding(.horizontal, 8)
                    extraLargeTryNow(b)
                        .frame(width: inner * 0.45, alignment: .topLeading)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func extraLargeHeadlines(_ b: Briefing) -> some View {
        ViewThatFits(in: .vertical) {
            extraLargeHeadlineList(b, restLines: 2)
            extraLargeHeadlineList(b, restLines: 0)
        }
    }

    private func extraLargeHeadlineList(_ b: Briefing, restLines: Int) -> some View {
        let shown = headlineCount(b)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<shown, id: \.self) { i in
                if i > 0 {
                    Spacer(minLength: 12)
                }
                headlineLink(b, i, lines: 2, font: Typo.wLede,
                             rest: restLines > 0 ? BriefingText.rest(b.headline[i]) : nil,
                             restLines: restLines)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func extraLargeTryNow(_ b: Briefing) -> some View {
        ViewThatFits(in: .vertical) {
            extraLargeTryNowList(b, count: 3)
            extraLargeTryNowList(b, count: 2)
            extraLargeTryNowList(b, count: 1)
        }
    }

    private func extraLargeTryNowList(_ b: Briefing, count: Int) -> some View {
        let shown = min(count, b.tryNow.count)
        return VStack(alignment: .leading, spacing: 0) {
            sectionLabel(BriefingSection.tryNow.title)
                .padding(.bottom, 8)
            ForEach(0..<shown, id: \.self) { i in
                if i > 0 {
                    Spacer(minLength: 12)
                }
                pickLink(b, i, summaryLines: 2)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    // MARK: 잠금 화면 직사각형: sunrise + "아침 브리핑 · 어제" / 첫 리드 3줄 → 2줄

    private func rectangular(_ b: Briefing) -> some View {
        ViewThatFits(in: .vertical) {
            rectLayout(b, lines: 3)
            rectLayout(b, lines: 2)
        }
        .widgetURL(DeepLink.briefing(headline: 0))
    }

    /// 오늘 것이면 "아침 브리핑", 지난 것이면 "아침 브리핑 · 어제" / "아침 브리핑 · 12월 5일"
    private var rectTitle: String {
        switch day {
        case .yesterday, .older:
            return "아침 브리핑 · " + day.short
        case .today, .unknown:
            return "아침 브리핑"
        }
    }

    private func rectLayout(_ b: Briefing, lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Image(systemName: "sunrise")
                Text(rectTitle)
                    .lineLimit(1, reservesSpace: true)
            }
            .font(Typo.wEyebrow)
            .widgetAccentable()
            Text(BriefingText.widgetLine(b, 0))
                .font(.footnote)
                .lineLimit(lines, reservesSpace: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 핵심 줄

/// 번호(면 없는 포인트 글자, 폭 16) + 리드 lines줄(+ 나머지 restLines줄, .secondary).
/// 번호 색: fullColor = 포인트, accented = widgetAccentable, vibrant = .primary 굵게.
struct BriefingLine: View {
    private let index: Int
    private let text: String
    private let lines: Int
    private let font: Font
    private let rest: String?
    private let restLines: Int

    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .caption) private var numberWidth: CGFloat = 16

    init(index: Int, text: String, lines: Int, font: Font, rest: String? = nil, restLines: Int = 0) {
        self.index = index
        self.text = text
        self.lines = lines
        self.font = font
        self.rest = rest
        self.restLines = restLines
    }

    private var tone: WidgetTone {
        WidgetTone(mode: renderingMode, showsBackground: showsBackground, scheme: colorScheme)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(String(index + 1))
                .font(Typo.wHeader.monospacedDigit())
                .fontWeight(tone.boldEmphasis ? Font.Weight.bold : nil)
                .foregroundStyle(tone.accent)
                .widgetAccentable()
                .lineLimit(1, reservesSpace: true)
                .frame(width: numberWidth, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(text)
                    .font(font)
                    .foregroundStyle(.primary)
                    .lineLimit(lines, reservesSpace: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let rest, restLines > 0 {
                    Text(rest)
                        .font(Typo.wSlotBody)
                        .foregroundStyle(.secondary)
                        .lineLimit(restLines, reservesSpace: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
