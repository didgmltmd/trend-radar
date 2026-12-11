import SwiftUI
import WidgetKit

// 위젯 공용 조각(명세 E-0, E-5, E-6).
// - 바탕(containerBackground)·색 체계·글자 상한은 WidgetChrome 한 곳에서만 건다.
// - 위젯 뷰 안에서는 지금 시각을 직접 부르지 않는다. 시각은 늘 entry.date를 받아 쓴다.
// - 모든 Text는 lineLimit(n, reservesSpace: true)로 줄 수를 예약한다(글 길이와 무관하게 높이 고정).

// MARK: - 스타일 결정

/// 라이트 홈 화면에서도 남색 바탕을 쓸지(명세 J-1, 결정 자리 한 줄).
enum WidgetStyle {
    static let navyInLight = true
}

/// 위젯 공용 판단·글 도우미(지어내지 않고 Shared 규칙을 조합만 한다).
enum WidgetBits {
    static func isAccessory(_ family: WidgetFamily) -> Bool {
        family == .accessoryCircular || family == .accessoryRectangular || family == .accessoryInline
    }

    /// 줄 머리 이름. 설명이 있으면 이름, 없으면 출처 이름(주 문장이 원문 제목이라 겹치지 않게).
    static func label(_ item: TrendItem, _ ex: Explanation?) -> String {
        ItemText.isExplained(ex) ? ItemText.name(item, ex) : sourceLabel(item)
    }

    static func sourceLabel(_ item: TrendItem) -> String {
        SourceStyle.label(item.source, publisher: item.publisher)
    }

    /// 올라온 시각 "오전 8:37" / "어제 오후 11:02" / "12월 4일". 모르면 nil.
    static func time(_ item: TrendItem, now: Date) -> String? {
        guard let d = TimeText.date(item.publishedAt) ?? TimeText.date(item.createdAt) else { return nil }
        return TimeText.clock(d, now: now)
    }

    /// "출처 · 시각"(시각을 모르면 출처만)
    static func sourceAndTime(_ item: TrendItem, now: Date) -> String {
        var pieces: [String] = [sourceLabel(item)]
        if let t = time(item, now: now) { pieces.append(t) }
        return pieces.joined(separator: " · ")
    }

    /// VoiceOver 한 줄: 주인공 → 이름 → 출처 → 상태 → 지표(명세 D-10).
    static func spoken(_ item: TrendItem, _ ex: Explanation?, status: ItemStatus?) -> String {
        var pieces: [String] = [ItemText.main(item, ex)]
        if ItemText.isExplained(ex) { pieces.append(ItemText.name(item, ex)) }
        pieces.append(sourceLabel(item))
        if let status { pieces.append(status.text) }
        if let metric = MetricText.short(item) { pieces.append(metric.text) }
        return pieces.joined(separator: ", ")
    }
}

// MARK: - 렌더링 모드별 색(명세 E-6)

/// 렌더링 모드에 따른 색 고르기. 글자는 .primary/.secondary로만 칠하고, hex 색은 출처·포인트·신호·경고 넷뿐이다.
/// 개편 v3(명세 2장): 포인트(accent)는 머리 기호·브리핑 번호, 신호(signal)는 늘어난 숫자·"오늘 처음"(앱의 신호점·급상승과 같은 역할).
struct WidgetTone {
    let mode: WidgetRenderingMode
    let showsBackground: Bool
    let scheme: ColorScheme

    init(mode: WidgetRenderingMode, showsBackground: Bool, scheme: ColorScheme) {
        self.mode = mode
        self.showsBackground = showsBackground
        self.scheme = scheme
    }

    var isFullColor: Bool { mode == .fullColor }
    var isVibrant: Bool { mode == .vibrant }

    /// 바탕이 남색인지(남색이면 WidgetChrome이 색 체계를 dark로 넘긴다).
    private var onNavy: Bool { WidgetStyle.navyInLight || scheme == .dark }

    /// 머리 기호, 브리핑 번호. fullColor가 아니면 .primary(틴트는 widgetAccentable이 칠함).
    var accent: Color {
        guard isFullColor else { return Color.primary }
        return onNavy ? Palette.onBrandAccent : Palette.color(.accent, scheme)
    }

    /// 늘어난 숫자, "오늘 처음"(신호·급상승, 개편 v3 토큰 signal). 남색 위는 다크 값(#FF8A3D).
    /// fullColor가 아니면 .primary(틴트는 widgetAccentable이 칠함, vibrant는 굵기로 강조).
    var signal: Color {
        guard isFullColor else { return Color.primary }
        return Palette.color(.signal, onNavy ? .dark : scheme)
    }

    /// 오래됨·받기 실패. fullColor가 아니면 기호 모양으로만 구분한다.
    var warning: Color {
        guard isFullColor else { return Color.primary }
        return onNavy ? Palette.onBrandWarning : Palette.color(.warning, scheme)
    }

    /// 출처색(남색 위는 다크 값). fullColor가 아니면 .secondary.
    func source(_ source: String) -> Color {
        guard isFullColor else { return Color.secondary }
        return SourceStyle.color(source, onNavy ? .dark : scheme)
    }

    /// XL 특집 카드를 면으로 칠할지(아니면 테두리). accented·바탕 없음(StandBy)은 면을 칠하지 않는다.
    var usesCardFill: Bool { isFullColor && showsBackground }

    var cardFill: Color { onNavy ? Color.white.opacity(0.06) : Palette.color(.surface, scheme) }

    var cardBorder: Color { Color.primary.opacity(0.25) }

    /// 구분선. vibrant(잠금 화면)는 숨긴다.
    var divider: Color {
        if isVibrant { return Color.clear }
        guard isFullColor else { return Color.primary.opacity(0.15) }
        return onNavy ? Color.white.opacity(0.12) : Palette.color(.hairline, scheme)
    }

    /// placeholder 막대
    var skeleton: Color {
        guard isFullColor else { return Color.primary.opacity(0.15) }
        return onNavy ? Color.white.opacity(0.12) : Palette.color(.surface, scheme)
    }

    /// vibrant에서는 강조를 색 대신 굵기로.
    var boldEmphasis: Bool { isVibrant }
}

// MARK: - 숫자 글꼴

/// 위젯 숫자 글꼴(개편 v3 명세 2장 "숫자는 rounded + monospacedDigit"). 크기·굵기는 같은 자리의 Typo 위젯 글자와 같아
/// 줄 높이·배치가 그대로다(모양만 앱 숫자와 맞춘다).
enum WidgetNumeral {
    /// 줄 머리 지표(Typo.wEyebrow와 같은 caption2 semibold)
    static let eyebrow: Font = .system(.caption2, design: .rounded, weight: .semibold).monospacedDigit()
    /// 줄 지표(Typo.wMain semibold와 같은 footnote semibold)
    static let row: Font = .system(.footnote, design: .rounded, weight: .semibold).monospacedDigit()
    /// 브리핑 번호(Typo.wHeader와 같은 caption semibold)
    static let index: Font = .system(.caption, design: .rounded, weight: .semibold).monospacedDigit()
}

// MARK: - 크롬(바탕·색 체계·글자 상한을 여기서만)

struct WidgetChrome: ViewModifier {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.colorScheme) private var colorScheme

    init() {}

    func body(content: Content) -> some View {
        content
            .environment(\.colorScheme, contentScheme)
            .dynamicTypeSize(...typeSizeCap)
            .containerBackground(for: .widget) {
                WidgetSurface(family: family)
            }
    }

    private var isAccessory: Bool { WidgetBits.isAccessory(family) }

    /// 홈 화면 남색 바탕(fullColor, 바탕 보임)일 때만 dark로 넘겨 .primary가 흰색이 되게 한다.
    /// 틴트·잠금 화면·바탕 없음에서는 강제하지 않는다(명세 G-2).
    private var contentScheme: ColorScheme {
        let navy = !isAccessory && (WidgetStyle.navyInLight || colorScheme == .dark)
        let force = navy && renderingMode == .fullColor && showsBackground
        return force ? .dark : colorScheme
    }

    /// 홈 화면 xxLarge, 잠금 화면 xLarge
    private var typeSizeCap: DynamicTypeSize { isAccessory ? .xLarge : .xxLarge }
}

extension View {
    /// 각 위젯의 StaticConfiguration 클로저에서 한 번만 붙인다.
    func widgetChrome() -> some View {
        modifier(WidgetChrome())
    }
}

/// 위젯 바탕. accessory는 투명, 그 밖은 단색 남색(J-1에 따라 라이트는 흰색일 수 있음). 고리·번짐·그라데이션 없음.
struct WidgetSurface: View {
    let family: WidgetFamily
    @Environment(\.colorScheme) private var colorScheme

    init(family: WidgetFamily) {
        self.family = family
    }

    var body: some View {
        if WidgetBits.isAccessory(family) {
            Color.clear
        } else if WidgetStyle.navyInLight || colorScheme == .dark {
            Palette.brandNavy
        } else {
            Color.white
        }
    }
}

// MARK: - 머리 줄

enum WidgetHeaderTrailing {
    /// 지금 뜨는·새로 나온: 신선도 시각(now = entry.date)
    case freshness(Freshness, now: Date)
    /// 아침 브리핑: "오늘 아침" / "어제" / "12월 5일"(중립색)
    case day(BriefingDay)
    case none
}

/// 머리 줄(높이 ≈ 15). 왼쪽 기호 + 제목(묶어서 widgetAccentable), 오른쪽 시각·날짜.
struct WidgetHeader: View {
    private let symbol: String
    private let title: String
    private let trailing: WidgetHeaderTrailing
    private let link: URL?

    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.colorScheme) private var colorScheme

    init(symbol: String, title: String, trailing: WidgetHeaderTrailing, link: URL? = nil) {
        self.symbol = symbol
        self.title = title
        self.trailing = trailing
        self.link = link
    }

    private var tone: WidgetTone {
        WidgetTone(mode: renderingMode, showsBackground: showsBackground, scheme: colorScheme)
    }

    var body: some View {
        if let link {
            Link(destination: link) {
                line
            }
        } else {
            line
        }
    }

    private var line: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Image(systemName: symbol)
                    .foregroundStyle(tone.accent)
                Text(title)
                    .foregroundStyle(.primary)
                    .lineLimit(1, reservesSpace: true)
            }
            .font(Typo.wHeader)
            .widgetAccentable()
            Spacer(minLength: 4)
            trailingView
                .layoutPriority(1)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var trailingView: some View {
        switch trailing {
        case .freshness(let freshness, let now):
            if freshness.isWarning {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Image(systemName: "exclamationmark.circle.fill")
                    if let time = freshness.widgetTime(now: now) {
                        Text(time)
                            .lineLimit(1, reservesSpace: true)
                    }
                }
                .font(Typo.wTime)
                .foregroundStyle(tone.warning)
            } else if let time = freshness.widgetTime(now: now) {
                Text(time)
                    .font(Typo.wTime)
                    .foregroundStyle(Self.isAging(freshness) ? Color.primary : Color.secondary)
                    .lineLimit(1, reservesSpace: true)
            }
        case .day(let day):
            if !day.short.isEmpty {
                Text(day.short)
                    .font(Typo.wTime)
                    .foregroundStyle(.secondary)
                    .lineLimit(1, reservesSpace: true)
            }
        case .none:
            EmptyView()
        }
    }

    /// 4~12시간이면 시각을 .primary로(명세 C-4)
    private static func isAging(_ freshness: Freshness) -> Bool {
        if case .aging = freshness { return true }
        return false
    }
}

// MARK: - 줄 머리 조각

/// 줄 머리 왼쪽: [출처 기호] 이름 · 출처 등 · 상태(가독성 명세 3-9).
/// name은 .primary(이름을 또렷하게. 줄의 주인공은 여전히 아래 한국어 한 줄), parts·N일째는 .secondary, "오늘 처음"만 포인트.
struct WidgetEyebrow: View {
    private let source: String?
    private let name: String?
    private let parts: [String]
    private let status: ItemStatus?

    init(source: String?, name: String? = nil, parts: [String], status: ItemStatus?) {
        self.source = source
        self.name = name
        self.parts = parts
        self.status = status
    }

    private var shownName: String? {
        guard let name, !name.isEmpty else { return nil }
        return name
    }

    private var joined: String {
        parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            if let source {
                SourceGlyph(source: source)
                    .accessibilityHidden(true)
            }
            if let shownName {
                Text(shownName)
                    .font(Typo.wEyebrow)
                    .foregroundStyle(.primary)
                    .lineLimit(1, reservesSpace: true)
            }
            if !joined.isEmpty {
                if shownName != nil {
                    dot
                }
                Text(joined)
                    .font(Typo.wEyebrow)
                    .foregroundStyle(.secondary)
                    .lineLimit(1, reservesSpace: true)
            }
            if let status {
                if shownName != nil || !joined.isEmpty {
                    dot
                }
                WidgetStatusText(status: status)
            }
        }
    }

    private var dot: some View {
        Text("·")
            .font(Typo.wEyebrow)
            .foregroundStyle(.secondary)
            .lineLimit(1, reservesSpace: true)
    }
}

/// "오늘 처음"(신호색, accentable) / "N일째"(.secondary)
struct WidgetStatusText: View {
    private let status: ItemStatus

    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.colorScheme) private var colorScheme

    init(status: ItemStatus) {
        self.status = status
    }

    private var tone: WidgetTone {
        WidgetTone(mode: renderingMode, showsBackground: showsBackground, scheme: colorScheme)
    }

    private var isNew: Bool { status == .newToday }

    var body: some View {
        Text(status.text)
            .font(Typo.wEyebrow)
            .fontWeight((isNew && tone.boldEmphasis) ? Font.Weight.bold : nil)
            .foregroundStyle(isNew ? tone.signal : Color.secondary)
            .widgetAccentable(isNew)
            .lineLimit(1, reservesSpace: true)
    }
}

/// 지표 숫자 크기. eyebrow = 줄 머리 글자 크기(XL 특집 카드), row = large·XL 줄과 Hot small 둘째 줄(값 13 semibold).
enum WidgetMetricSize {
    case eyebrow, row
}

/// 지표 "오늘 별" .secondary + "+2,723" 신호색(accentable) + 꼬리("680점"의 "점") .secondary.
/// 값: .eyebrow = wEyebrow, .row = wMain semibold. 강조(늘어난 별)는 포인트 + widgetAccentable(vibrant는 굵게),
/// 강조 아님은 크기와 상관없이 .secondary다. .row 값(13 semibold)이 .primary면 바로 아래 주 문장(13 medium .primary)보다
/// 무거워 줄마다 숫자가 먼저 보이므로, 앱 MetricLabel(강조 아님 ink2)과 같이 색을 한 단계 낮춘다(가독성 명세 1절 #1·0-2 B-1).
/// 앞 낱말·꼬리는 늘 wEyebrow .secondary. Text를 HStack으로 둔다(Text + Text 금지).
struct WidgetMetric: View {
    private let parts: MetricParts
    private let size: WidgetMetricSize

    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.colorScheme) private var colorScheme

    init(parts: MetricParts, size: WidgetMetricSize = .eyebrow) {
        self.parts = parts
        self.size = size
    }

    private var tone: WidgetTone {
        WidgetTone(mode: renderingMode, showsBackground: showsBackground, scheme: colorScheme)
    }

    private var valueFont: Font {
        switch size {
        case .eyebrow: return WidgetNumeral.eyebrow
        case .row: return WidgetNumeral.row
        }
    }

    private var valueColor: Color {
        parts.emphasized ? tone.signal : Color.secondary
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            if let lead = parts.lead {
                Text(lead)
                    .font(Typo.wEyebrow)
                    .foregroundStyle(.secondary)
                    .lineLimit(1, reservesSpace: true)
            }
            Text(parts.value)
                .font(valueFont)
                .fontWeight((parts.emphasized && tone.boldEmphasis) ? Font.Weight.bold : nil)
                .foregroundStyle(valueColor)
                .widgetAccentable(parts.emphasized)
                .lineLimit(1, reservesSpace: true)
                .contentTransition(.numericText())
            if let suffix = parts.suffix, !suffix.isEmpty {
                Text(suffix)
                    .font(Typo.wEyebrow)
                    .foregroundStyle(.secondary)
                    .lineLimit(1, reservesSpace: true)
            }
        }
        .fixedSize()
    }
}

/// 줄 오른쪽 끝: 지표(없으면 시각) 또는 시각
enum WidgetRowTrailing {
    case metric, time
}

/// size == .row면 값이 지표든 시각이든 없든 늘 wMain semibold 한 줄 높이를 예약한다(보이지 않는 글 위에 기준선으로 겹침).
/// 줄 머리 높이가 데이터와 무관해 large 사다리가 데이터에 따라 L5↔L4로 바뀌지 않는다.
struct WidgetRowEnd: View {
    private let item: TrendItem
    private let trailing: WidgetRowTrailing
    private let now: Date
    private let size: WidgetMetricSize

    init(item: TrendItem, trailing: WidgetRowTrailing, now: Date, size: WidgetMetricSize = .eyebrow) {
        self.item = item
        self.trailing = trailing
        self.now = now
        self.size = size
    }

    var body: some View {
        switch size {
        case .eyebrow:
            value
        case .row:
            ZStack(alignment: Alignment(horizontal: .trailing, vertical: .firstTextBaseline)) {
                Text(" ")
                    .font(Typo.wMain.weight(.semibold))
                    .lineLimit(1, reservesSpace: true)
                    .hidden()
                    .accessibilityHidden(true)
                value
            }
        }
    }

    @ViewBuilder private var value: some View {
        switch trailing {
        case .metric:
            if let metric = MetricText.short(item) {
                WidgetMetric(parts: metric, size: size)
            } else if let time = WidgetBits.time(item, now: now) {
                timeText(time)
            }
        case .time:
            if let time = WidgetBits.time(item, now: now) {
                timeText(time)
            }
        }
    }

    private func timeText(_ time: String) -> some View {
        Text(time)
            .font(Typo.wTime)
            .foregroundStyle(.secondary)
            .lineLimit(1, reservesSpace: true)
            .fixedSize()
    }
}

// MARK: - 줄

/// large·XL 공통 줄(높이 = 머리 16.25 + 2 + 주 문장 2줄 32.5 = 50.75. 머리는 오른쪽 끝이 .row 높이를 늘 예약한다).
/// 설명 있음: 머리 [기호 이름(.primary) · 상태 | 지표(.row)] → [기호 이름 | 지표]. 출처 이름은 기호가 대신하므로 뺀다.
/// 설명 없음: [기호 출처 · 도메인 등 | 지표/시각]이고 주 문장 자리에 원문 제목이 온다.
/// 주 문장(한국어 한 줄)이 줄의 주인공이다(wMain .primary 2줄).
struct WidgetRow: View {
    private let item: TrendItem
    private let ex: Explanation?
    private let status: ItemStatus?
    private let trailing: WidgetRowTrailing
    private let now: Date
    private let mainLines: Int

    init(item: TrendItem, ex: Explanation?, status: ItemStatus?, trailing: WidgetRowTrailing,
         now: Date, mainLines: Int = 2) {
        self.item = item
        self.ex = ex
        self.status = status
        self.trailing = trailing
        self.now = now
        self.mainLines = mainLines
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                eyebrow
                Spacer(minLength: 0)
                WidgetRowEnd(item: item, trailing: trailing, now: now, size: .row)
                    .layoutPriority(1)
            }
            Text(ItemText.main(item, ex))
                .font(Typo.wMain)
                .foregroundStyle(.primary)
                .lineLimit(mainLines, reservesSpace: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(WidgetBits.spoken(item, ex, status: status)))
    }

    private var name: String { ItemText.name(item, ex) }
    private var sourceName: String { WidgetBits.sourceLabel(item) }
    private var detail: [String] { ItemText.secondary(item, ex).map { [$0] } ?? [] }

    @ViewBuilder private var eyebrow: some View {
        if ItemText.isExplained(ex) {
            ViewThatFits(in: .horizontal) {
                WidgetEyebrow(source: item.source, name: name, parts: [], status: status)
                WidgetEyebrow(source: item.source, name: name, parts: [], status: nil)
            }
        } else {
            ViewThatFits(in: .horizontal) {
                WidgetEyebrow(source: item.source, parts: [sourceName] + detail, status: status)
                WidgetEyebrow(source: item.source, parts: [sourceName], status: status)
                WidgetEyebrow(source: item.source, parts: [sourceName], status: nil)
            }
        }
    }
}

/// 중간 크기의 단. [기호 이름 · 상태] → [기호 이름] 1줄 / 4 / 주 문장 mainLines줄.
/// 설명 있는 이름은 .primary, 설명이 없어 출처 이름을 쓰면 .secondary(줄과 같은 규칙).
/// eyebrow == .time이면 [기호 출처 · 시각](새로 나온, 바뀌지 않음). 지표 줄은 넣지 않는다(단 높이 126 경계, 6절).
struct WidgetColumn: View {
    private let item: TrendItem
    private let ex: Explanation?
    private let status: ItemStatus?
    private let eyebrow: WidgetRowTrailing
    private let now: Date
    private let mainLines: Int

    init(item: TrendItem, ex: Explanation?, status: ItemStatus?, eyebrow: WidgetRowTrailing,
         now: Date, mainLines: Int) {
        self.item = item
        self.ex = ex
        self.status = status
        self.eyebrow = eyebrow
        self.now = now
        self.mainLines = mainLines
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            head
            Text(ItemText.main(item, ex))
                .font(Typo.wMain)
                .foregroundStyle(.primary)
                .lineLimit(mainLines, reservesSpace: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(WidgetBits.spoken(item, ex, status: status)))
    }

    @ViewBuilder private var head: some View {
        switch eyebrow {
        case .metric:
            if ItemText.isExplained(ex) {
                ViewThatFits(in: .horizontal) {
                    WidgetEyebrow(source: item.source, name: ItemText.name(item, ex), parts: [], status: status)
                    WidgetEyebrow(source: item.source, name: ItemText.name(item, ex), parts: [], status: nil)
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    WidgetEyebrow(source: item.source, parts: [WidgetBits.sourceLabel(item)], status: status)
                    WidgetEyebrow(source: item.source, parts: [WidgetBits.sourceLabel(item)], status: nil)
                }
            }
        case .time:
            WidgetEyebrow(source: item.source, parts: [WidgetBits.sourceAndTime(item, now: now)], status: nil)
        }
    }
}

/// 줄 여러 개를 구분선으로 나눠 세로로. 남는 높이는 줄 사이 Spacer가 나눈다. 줄마다 Link.
struct WidgetRowList: View {
    private let items: [TrendItem]
    private let snapshot: Snapshot
    private let list: FeedListKey
    private let trailing: WidgetRowTrailing
    private let now: Date

    init(items: [TrendItem], snapshot: Snapshot, list: FeedListKey, trailing: WidgetRowTrailing, now: Date) {
        self.items = items
        self.snapshot = snapshot
        self.list = list
        self.trailing = trailing
        self.now = now
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<items.count, id: \.self) { i in
                if i > 0 {
                    Spacer(minLength: 5)
                    WidgetDivider()
                    Spacer(minLength: 5)
                }
                row(items[i])
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func row(_ item: TrendItem) -> some View {
        let ex = snapshot.explanation(item)
        return Link(destination: DeepLink.item(item, list: list, ex: ex)) {
            WidgetRow(item: item, ex: ex, status: snapshot.status(of: item), trailing: trailing, now: now)
        }
    }
}

/// 두 단에 줄을 perColumn개씩(왼쪽 단 위→아래, 그다음 오른쪽 단). 단 사이 16.
struct WidgetRowColumns: View {
    private let items: [TrendItem]
    private let snapshot: Snapshot
    private let list: FeedListKey
    private let trailing: WidgetRowTrailing
    private let now: Date
    private let perColumn: Int

    init(items: [TrendItem], snapshot: Snapshot, list: FeedListKey, trailing: WidgetRowTrailing,
         now: Date, perColumn: Int) {
        self.items = items
        self.snapshot = snapshot
        self.list = list
        self.trailing = trailing
        self.now = now
        self.perColumn = perColumn
    }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            WidgetRowList(items: Array(items.prefix(perColumn)), snapshot: snapshot, list: list,
                          trailing: trailing, now: now)
            WidgetRowList(items: Array(items.dropFirst(perColumn).prefix(perColumn)), snapshot: snapshot, list: list,
                          trailing: trailing, now: now)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// 구분선(1px). fullColor 흰 12%, accented .primary 15%, vibrant 숨김.
struct WidgetDivider: View {
    private let axis: Axis

    @Environment(\.displayScale) private var displayScale
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.colorScheme) private var colorScheme

    init(axis: Axis = .horizontal) {
        self.axis = axis
    }

    private var tone: WidgetTone {
        WidgetTone(mode: renderingMode, showsBackground: showsBackground, scheme: colorScheme)
    }

    private var thickness: CGFloat { 1 / max(displayScale, 1) }

    var body: some View {
        if axis == .horizontal {
            Rectangle()
                .fill(tone.divider)
                .frame(height: thickness)
                .accessibilityHidden(true)
        } else {
            Rectangle()
                .fill(tone.divider)
                .frame(width: thickness)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - 빈·실패·placeholder (명세 E-5)

/// 남은 영역 가운데 문장(+ 레이더 고리 40 정지 또는 기호).
struct WidgetMessage: View {
    private let symbol: String?
    private let rings: Bool
    private let title: String

    init(symbol: String?, rings: Bool, title: String) {
        self.symbol = symbol
        self.rings = rings
        self.title = title
    }

    var body: some View {
        VStack(spacing: 8) {
            if rings {
                RadarRings(size: 40)
            } else if let symbol {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            Text(title)
                .font(Typo.wMain)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2, reservesSpace: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 빈·실패 화면. 홈 화면은 머리 줄을 남기고 남은 영역 가운데에 문장(small은 기호 없이 문장만).
/// 잠금 화면 직사각형은 [제목] / 문장, 한 줄은 제목(없으면 문장), 원형은 기호만.
struct WidgetEmptyState: View {
    private let family: WidgetFamily
    private let header: WidgetHeader
    private let symbol: String?
    private let rings: Bool
    private let title: String
    private let lockTitle: String?
    private let lockText: String

    init(family: WidgetFamily, header: WidgetHeader, symbol: String?, rings: Bool, title: String,
         lockTitle: String?, lockText: String) {
        self.family = family
        self.header = header
        self.symbol = symbol
        self.rings = rings
        self.title = title
        self.lockTitle = lockTitle
        self.lockText = lockText
    }

    var body: some View {
        switch family {
        case .accessoryInline:
            Text(lockTitle ?? lockText)
                .lineLimit(1, reservesSpace: true)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 0) {
                if let lockTitle {
                    Text(lockTitle)
                        .font(Typo.wEyebrow)
                        .lineLimit(1, reservesSpace: true)
                        .widgetAccentable()
                }
                Text(lockText)
                    .font(.footnote)
                    .lineLimit(2, reservesSpace: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: symbol ?? "dot.radiowaves.left.and.right")
                    .font(.title3)
                    .widgetAccentable()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(lockTitle ?? lockText))
        case .systemSmall:
            VStack(alignment: .leading, spacing: 0) {
                header
                WidgetMessage(symbol: nil, rings: false, title: title)
            }
        default:
            VStack(alignment: .leading, spacing: 0) {
                header
                WidgetMessage(symbol: symbol, rings: rings, title: title)
            }
        }
    }
}

/// 캐시가 없을 때의 placeholder. 같은 줄 자리의 둥근 막대(흰 12%), 글자 없음.
/// 막대 높이: 머리 줄 10, 줄 머리·구역 이름 8, 글 줄 9(묶음 안 간격 4). 묶음 사이 8(브리핑은 실제 배치 간격: 핵심 줄 사이 12,
/// 써 볼 것 large 4·4, XL 구역 이름 → 첫 항목 8·항목 사이 12).
/// 모양은 각 위젯의 가장 풍성한 변형을 따른다(가독성 명세 3-2·3-9).
///   Hot small = [4줄] + [줄 머리 + 지표 1줄], 새로 나온 small = [4줄] + [줄 머리],
///   브리핑 large = [3 × 번호 없는 2줄] → 구분선 → [구역 이름 + 3 × (이름 1줄 + 요약 1줄)],
///   브리핑 XL = 왼쪽 [3 × 3줄] | 오른쪽 [구역 이름 + 3 × (이름 1줄 + 요약 2줄)].
struct WidgetSkeleton: View {
    private let family: WidgetFamily
    private let kind: String

    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.colorScheme) private var colorScheme

    init(family: WidgetFamily, kind: String) {
        self.family = family
        self.kind = kind
    }

    private var tone: WidgetTone {
        WidgetTone(mode: renderingMode, showsBackground: showsBackground, scheme: colorScheme)
    }

    /// 막대 묶음 하나: 머리 막대(있으면) + 글 줄 막대 lines개. gap은 앞 묶음과의 간격, divider면 간격 가운데 구분선.
    private struct Block {
        enum Head {
            case none
            case eyebrow    // 줄 머리(기호 이름 · 상태 | 지표): 높이 8, 오른쪽 40 비움
            case label      // 구역 이름(써 볼 것): 높이 8, 폭 56 이하
            case title      // 이름 1줄(써 볼 것 이름): 높이 9, 폭 120 이하
        }

        var head: Head = .none
        var lines: Int = 0
        var gap: CGFloat = 8
        var divider = false
    }

    var body: some View {
        switch family {
        case .accessoryInline:
            Text("기술 레이더")
                .lineLimit(1, reservesSpace: true)
        case .accessoryCircular:
            AccessoryWidgetBackground()
        case .accessoryRectangular:
            column([Block(head: .eyebrow, lines: 3)])
                .accessibilityHidden(true)
        default:
            VStack(alignment: .leading, spacing: 0) {
                bar(height: 10)
                    .frame(width: 84)
                HStack(alignment: .top, spacing: 16) {
                    ForEach(0..<columns.count, id: \.self) { i in
                        column(columns[i])
                    }
                }
                .padding(.top, 8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .accessibilityHidden(true)
        }
    }

    private var isBriefing: Bool { kind == WidgetKinds.briefing }
    private var isHot: Bool { kind == WidgetKinds.hot }

    /// 단마다 묶음 목록(왼쪽 단부터)
    private var columns: [[Block]] {
        switch family {
        case .systemSmall:
            if isBriefing { return [[Block(lines: 4)]] }
            if isHot { return [[Block(lines: 4), Block(head: .eyebrow, lines: 1)]] }
            return [[Block(lines: 4), Block(head: .eyebrow)]]
        case .systemMedium:
            if isBriefing { return [Array(repeating: Block(lines: 2), count: 3)] }
            return Array(repeating: [Block(head: .eyebrow, lines: 4)], count: 2)
        case .systemLarge:
            if isBriefing { return [briefingHeadlines(lines: 2) + briefingTryNow(summaryLines: 1, gap: 4)] }
            return [Array(repeating: Block(head: .eyebrow, lines: 2), count: 5)]
        case .systemExtraLarge:
            if isBriefing {
                return [briefingHeadlines(lines: 3),
                        [Block(head: .label)] + briefingTryNowItems(summaryLines: 2, firstGap: 8, gap: 12)]
            }
            let rows = Array(repeating: Block(head: .eyebrow, lines: 2), count: 5)
            return [rows, rows]
        default:
            return [[Block(head: .eyebrow, lines: 3)]]
        }
    }

    /// 브리핑 핵심 줄 3개(번호 없는 막대, 사이 12)
    private func briefingHeadlines(lines: Int) -> [Block] {
        Array(repeating: Block(lines: lines, gap: 12), count: 3)
    }

    /// 브리핑 large 아래: 구분선 → 구역 이름 → 3 × (이름 1줄 + 요약 summaryLines줄). 이름 → 첫 항목·항목 사이 모두 gap
    private func briefingTryNow(summaryLines: Int, gap: CGFloat) -> [Block] {
        [Block(head: .label, gap: 21, divider: true)]
            + briefingTryNowItems(summaryLines: summaryLines, firstGap: gap, gap: gap)
    }

    /// 써 볼 것 항목 3개. firstGap = 구역 이름 → 첫 항목, gap = 항목 사이(BriefingWidgetViews 배치와 같은 값)
    private func briefingTryNowItems(summaryLines: Int, firstGap: CGFloat, gap: CGFloat) -> [Block] {
        (0..<3).map { i in Block(head: .title, lines: summaryLines, gap: i == 0 ? firstGap : gap) }
    }

    private func column(_ list: [Block]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<list.count, id: \.self) { i in
                if i > 0 {
                    gapView(list[i])
                }
                block(list[i])
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private func gapView(_ b: Block) -> some View {
        if b.divider {
            VStack(spacing: 0) {
                Color.clear
                    .frame(height: max((b.gap - 1) / 2, 0))
                WidgetDivider()
                Color.clear
                    .frame(height: max((b.gap - 1) / 2, 0))
            }
        } else {
            Color.clear
                .frame(height: b.gap)
        }
    }

    private func block(_ b: Block) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            switch b.head {
            case .none:
                EmptyView()
            case .eyebrow:
                bar(height: 8)
                    .padding(.trailing, 40)
            case .label:
                bar(height: 8)
                    .frame(maxWidth: 56)
            case .title:
                bar(height: 9)
                    .frame(maxWidth: 120)
            }
            ForEach(0..<b.lines, id: \.self) { j in
                bar(height: 9)
                    .padding(.trailing, j == b.lines - 1 ? 28 : 0)
            }
        }
    }

    /// 스켈레톤 막대 모서리 4(명세 C-3의 예외)
    private func bar(height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(tone.skeleton)
            .frame(height: height)
    }
}
