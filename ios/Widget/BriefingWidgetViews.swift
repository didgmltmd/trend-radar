import SwiftUI
import WidgetKit

// 아침 브리핑 위젯(명세 E-3, E-4, E-5).
// 줄 글은 BriefingText.widgetLine: 첫 문장을 자르기만 하고 괄호를 유지한다. 지어내지 않는다.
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

    // MARK: systemLarge: BL3T → BL3 → BL2

    @ViewBuilder private func large(_ b: Briefing) -> some View {
        if b.tryNow.isEmpty {
            ViewThatFits(in: .vertical) {
                largeLayout(b, lines: 3, withTry: false)
                largeLayout(b, lines: 2, withTry: false)
            }
            .widgetURL(DeepLink.briefing())
        } else {
            ViewThatFits(in: .vertical) {
                largeLayout(b, lines: 3, withTry: true)
                largeLayout(b, lines: 3, withTry: false)
                largeLayout(b, lines: 2, withTry: false)
            }
            .widgetURL(DeepLink.briefing())
        }
    }

    private func largeLayout(_ b: Briefing, lines: Int, withTry: Bool) -> some View {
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
                if withTry {
                    Spacer(minLength: 10)
                    WidgetDivider()
                    Spacer(minLength: 10)
                    largeTryNow(b)
                }
            }
            .padding(.top, 8)
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    /// "써 볼 것" + 이름 2개(누르면 today?pick=i)
    private func largeTryNow(_ b: Briefing) -> some View {
        let shown = min(b.tryNow.count, 2)
        return VStack(alignment: .leading, spacing: 4) {
            sectionLabel(BriefingSection.tryNow.title)
            ForEach(0..<shown, id: \.self) { i in
                Link(destination: DeepLink.briefing(pick: i)) {
                    Text(b.tryNow[i].name)
                        .font(Self.smallLedeFont)
                        .foregroundStyle(.primary)
                        .lineLimit(1, reservesSpace: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    // MARK: systemExtraLarge: 왼쪽 55% 핵심(리드+나머지 → 리드만), 오른쪽 45% 써 볼 것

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
                Link(destination: DeepLink.briefing(pick: i)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(b.tryNow[i].name)
                            .font(Typo.wEyebrow)
                            .foregroundStyle(.secondary)
                            .lineLimit(1, reservesSpace: true)
                        Text(b.tryNow[i].summary)
                            .font(Typo.wMain)
                            .foregroundStyle(.primary)
                            .lineLimit(2, reservesSpace: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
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
