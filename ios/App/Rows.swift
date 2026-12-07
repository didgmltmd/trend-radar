import SwiftUI
import UIKit

// 목록 줄(명세 D-1-1 BriefRow, D-2-1 FeedRow, D-4 TopicRow·Sparkline, D-5 SavedRow, D-1 ③ HeadlineItem).
// 모든 줄은 좌우 여백(screenGutter)을 스스로 넣고, 고른 줄·누른 줄 바탕은 모서리 12·좌우 8 들임이다.
// 화면은 줄을 가장자리까지 붙여 두고 줄 사이에 Hairline().screenGutter()를 둔다.
// 줄 수는 lineLimit(n, reservesSpace: true)로 예약해 글 길이·설명 유무와 상관없이 높이가 같다.

// MARK: - FeedRow

enum FeedRowTrailing {
    case metric                 // 지표(없으면 올라온 시각)
    case time                   // 올라온 시각(TimeText.relative)
    case saved(Date)            // "12월 6일 저장"
    case explainedAt(String)    // 설명 generatedAt → "12월 4일 정리"
}

/// 소식·검색·주제 상세 공용 줄. 머리(출처 · 상태 | 지표) / 주인공 한국어 2줄 / 보조 1줄.
struct FeedRow: View {
    private let display: RowDisplay
    private let isSelected: Bool

    init(item: TrendItem, ex: Explanation?, status: ItemStatus?, trailing: FeedRowTrailing, isSaved: Bool,
         isSelected: Bool = false) {
        let end: RowDisplay.Trailing
        switch trailing {
        case .metric:
            if let parts = MetricText.short(item) {
                end = .metric(parts)
            } else {
                end = RowText.timeTrailing(item.publishedAt)
            }
        case .time:
            end = RowText.timeTrailing(item.publishedAt)
        case .saved(let date):
            end = .text(RowText.savedOn(date))
        case .explainedAt(let raw):
            if let on = RowText.explainedOn(raw) {
                end = .text(on)
            } else {
                end = .empty
            }
        }
        display = RowDisplay(mark: .source(item.source),
                             sourceLabel: SourceStyle.label(item.source, publisher: item.publisher),
                             status: status,
                             main: ItemText.main(item, ex),
                             secondary: ItemText.secondary(item, ex),
                             trailing: end,
                             isSaved: isSaved)
        self.isSelected = isSelected
    }

    /// 피드에 없는 지난 설명(검색 '지난 설명' 묶음). 머리 = 출처 | "12월 4일 정리", 주인공 = oneLine, 보조 = 이름.
    init(past ex: Explanation, isSaved: Bool, isSelected: Bool = false) {
        display = RowText.pastDisplay(ex, isSaved: isSaved)
        self.isSelected = isSelected
    }

    /// X 글(소식 탭 X 구간). 머리 = X | 반응 수, 주인공 = 한국어 한 줄 요약, 보조 = 작성자 · @계정 · 올린 시각.
    /// 요약이 없으면 같은 자리·같은 크기에 "이 글은 한국어 요약이 없어요"(ink3). 원문 전문은 앱에 없다.
    init(post: XPost) {
        let summary = XText.summary(post)
        let time = TimeText.relative(post.createdAt)
        let end: RowDisplay.Trailing
        if let reactions = XText.reactions(post) {
            end = .metric(MetricParts(lead: nil, value: reactions, emphasized: false))
        } else {
            end = .empty
        }
        display = RowDisplay(mark: .source("x"),
                             sourceLabel: SourceStyle.label("x"),
                             status: nil,
                             main: summary ?? XText.noSummary,
                             secondary: XText.author(post),
                             trailing: end,
                             isSaved: false,
                             secondaryTail: time.isEmpty ? nil : time,
                             mainMuted: summary == nil)
        isSelected = false
    }

    var body: some View {
        RowLayout(display: display, isSelected: isSelected)
    }
}

/// FeedRow를 누를 수 있게 감싼 것: 누르면 기술 카드(open(.item, origin: 이 칸)), 꾹 누르면 저장·원문 열기·공유.
/// 저장 표시·고른 줄 표시·상태("오늘 처음"/"N일째")를 모델에서 읽는다. 소식·검색·주제 상세가 같이 쓴다.
struct FeedRowButton: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bookmarks: Bookmarks
    @Environment(\.navOrigin) private var origin
    @Environment(\.appTab) private var tab
    private let item: TrendItem
    private let trailing: FeedRowTrailing
    private let scope: PagingScope?

    /// scope: 넘기기 범위(PagingScope(label: 구간·칩·주제 이름, ids: 지금 보이는 목록의 id))
    init(item: TrendItem, trailing: FeedRowTrailing = .metric, scope: PagingScope? = nil) {
        self.item = item
        self.trailing = trailing
        self.scope = scope
    }

    var body: some View {
        let ex = model.snapshot.explanation(item)
        let route = Route.item(ItemRef(item: item, ex: ex, scope: scope))
        Button {
            model.open(route, origin: origin)
        } label: {
            FeedRow(item: item, ex: ex, status: model.snapshot.status(of: item), trailing: trailing,
                    isSaved: bookmarks.contains(id: item.id), isSelected: model.isSelected(route, in: tab))
        }
        .buttonStyle(RowPressStyle())
        .feedRowMenu(item: item, ex: ex)
    }
}

/// X 글 줄을 누를 수 있게 감싼 것: 누르면 X 원문을 앱 안 사파리로 연다(RootSheet.safari, 기술 카드 없음).
/// 꾹 누르면 "원문 열기" · "공유". 저장은 피드 항목만 된다.
struct XRowButton: View {
    @EnvironmentObject private var model: AppModel
    private let post: XPost

    init(post: XPost) {
        self.post = post
    }

    var body: some View {
        Button {
            if let raw = Clean.text(post.url) { model.openURL(raw) }
        } label: {
            FeedRow(post: post)
        }
        .buttonStyle(RowPressStyle())
        .accessibilityAddTraits(.isLink)
        .contextMenu {
            if let raw = Clean.text(post.url), let url = URL(string: raw) {
                Button {
                    model.openURL(raw)
                } label: {
                    Label("원문 열기", systemImage: "arrow.up.right")
                }
                ShareLink(item: url) {
                    Label("공유", systemImage: "square.and.arrow.up")
                }
            }
        }
    }
}

/// 꾹 누르기 메뉴(D-2-1): "저장"/"저장 취소" · "원문 열기" · "공유"
struct FeedRowMenu: ViewModifier {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bookmarks: Bookmarks
    private let item: TrendItem
    private let ex: Explanation?

    init(item: TrendItem, ex: Explanation?) {
        self.item = item
        self.ex = ex
    }

    func body(content: Content) -> some View {
        content.contextMenu {
            Button {
                bookmarks.toggle(Bookmarks.entry(item: item, ex: ex, snapshot: model.snapshot))
            } label: {
                if bookmarks.contains(id: item.id) {
                    Label("저장 취소", systemImage: "bookmark.slash")
                } else {
                    Label("저장", systemImage: "bookmark")
                }
            }
            Button {
                model.openURL(item.url)
            } label: {
                Label("원문 열기", systemImage: "arrow.up.right")
            }
            if let url = URL(string: item.url) {
                ShareLink(item: url) {
                    Label("공유", systemImage: "square.and.arrow.up")
                }
            }
        }
    }
}

extension View {
    func feedRowMenu(item: TrendItem, ex: Explanation?) -> some View {
        modifier(FeedRowMenu(item: item, ex: ex))
    }
}

// MARK: - SavedRow

/// 저장함 줄(D-5). FeedRow 뼈대: 머리(표시 + 출처 | "12월 6일 저장") / 주인공 2줄 / 보조 1줄.
struct SavedRow: View {
    private let display: RowDisplay
    private let isSelected: Bool

    init(entry: SavedEntry, isSelected: Bool = false) {
        display = RowText.savedDisplay(entry)
        self.isSelected = isSelected
    }

    var body: some View {
        RowLayout(display: display, isSelected: isSelected)
    }
}

// MARK: - FeedRow·SavedRow 공용 뼈대

/// 줄 하나에 그릴 값
private struct RowDisplay {
    enum Mark {
        case source(String)
        case briefing
    }

    enum Trailing {
        case metric(MetricParts)
        case text(String)
        case empty
    }

    var mark: Mark
    var sourceLabel: String
    var status: ItemStatus?
    var main: String
    var secondary: String?
    var trailing: Trailing
    var isSaved: Bool
    /// 보조 줄 끝에 늘 보이게 붙일 짧은 글(X 글의 올린 시각). 앞 글이 길면 앞 글만 줄어든다.
    var secondaryTail: String? = nil
    /// 주인공 자리에 내용 대신 안내 문장이 들어갔을 때(ink3)
    var mainMuted: Bool = false

    /// VoiceOver 읽는 순서: 주인공 → 보조 → 출처 → 상태 → 지표(→ 저장됨)
    var accessibilityText: String {
        var parts: [String] = [main]
        if let secondary { parts.append(secondary) }
        if let secondaryTail { parts.append(secondaryTail) }
        parts.append(sourceLabel)
        if let status { parts.append(status.text) }
        switch trailing {
        case .metric(let metric): parts.append(Self.spoken(metric))
        case .text(let text): parts.append(text)
        case .empty: break
        }
        if isSaved { parts.append("저장됨") }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// 지표를 읽는 글(D-10). 늘어난 별(github 강조 "오늘 별 +2,723")은 "오늘 별 2,723개 늘었어요"로 읽고,
    /// 그 밖은 화면 글 그대로 읽는다. 숫자는 화면 값을 그대로 쓴다(새 숫자를 만들지 않음).
    static func spoken(_ metric: MetricParts) -> String {
        guard metric.emphasized, let lead = metric.lead else { return metric.text }
        var number = Substring(metric.value)
        if number.first == "+" { number = number.dropFirst() }
        guard let first = number.first, first.isNumber else { return metric.text }
        return "\(lead) \(number)개 늘었어요"
    }
}

private struct RowLayout: View {
    private let display: RowDisplay
    private let isSelected: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .footnote) private var markSide: CGFloat = 18
    @ScaledMetric(relativeTo: .footnote) private var savedMarkSize: CGFloat = 11

    init(display: RowDisplay, isSelected: Bool) {
        self.display = display
        self.isSelected = isSelected
    }

    private var large: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Text(display.main)
                .font(Typo.rowMain)
                .foregroundStyle(display.mainMuted ? Palette.ink3 : Palette.ink)
                .lineLimit(large ? 3 : 2, reservesSpace: true)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 6)
            secondaryLine
                .padding(.top, 2)
        }
        .padding(.vertical, 14)
        .screenGutter()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                    .fill(Palette.accentSoft)
                    .padding(.horizontal, Space.s)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(display.accessibilityText)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// 보조 줄(rowSub ink2, 1줄 · 큰 글씨 2줄 예약). 끝 글(secondaryTail)이 있으면 앞 글만 줄이고 끝 글은 늘 보인다.
    @ViewBuilder
    private var secondaryLine: some View {
        if let tail = display.secondaryTail {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(display.secondary ?? " ")
                    .lineLimit(large ? 2 : 1, reservesSpace: true)
                    .multilineTextAlignment(.leading)
                Text(display.secondary == nil ? tail : " · " + tail)
                    .lineLimit(1)
                    .fixedSize()
                    .layoutPriority(1)
                Spacer(minLength: 0)
            }
            .font(Typo.rowSub)
            .foregroundStyle(Palette.ink2)
        } else {
            Text(display.secondary ?? " ")
                .font(Typo.rowSub)
                .foregroundStyle(Palette.ink2)
                .lineLimit(large ? 2 : 1, reservesSpace: true)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// 머리 줄. 큰 글씨(AX)에서는 늘 두 줄(1줄 = 표시 + 출처 · 상태, 2줄 = 지표)로 높이를 고정한다.
    @ViewBuilder
    private var header: some View {
        if large {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 0) {
                    mark
                        .padding(.trailing, 6)
                    sourceAndStatus
                    Spacer(minLength: Space.s)
                    savedMark
                }
                trailingView(placeholder: true)
            }
        } else {
            HStack(spacing: 0) {
                mark
                    .padding(.trailing, 6)
                sourceAndStatus
                Spacer(minLength: Space.s)
                savedMark
                trailingView(placeholder: false)
                    .fixedSize()
                    .layoutPriority(1)
            }
            .frame(minHeight: markSide)
        }
    }

    @ViewBuilder
    private var mark: some View {
        switch display.mark {
        case .source(let source):
            SourceMark(source: source, size: 18)
        case .briefing:
            BriefingMark(size: 18)
        }
    }

    /// 출처 이름(eyebrow.semibold ink2) + " · 오늘 처음"(accent semibold) / " · 4일째"(ink3)
    private var sourceAndStatus: some View {
        HStack(spacing: 0) {
            Text(display.sourceLabel)
                .font(Typo.eyebrowStrong)
                .foregroundStyle(Palette.ink2)
                .lineLimit(1)
            if let status = display.status {
                Text(" · " + status.text)
                    .font(status == .newToday ? Typo.eyebrowStrong : Typo.eyebrow)
                    .foregroundStyle(status == .newToday ? Palette.accent : Palette.ink3)
                    .lineLimit(1)
                    .layoutPriority(1)
            }
        }
    }

    /// 저장한 항목은 오른쪽 앞에 bookmark.fill(11pt, accent)
    @ViewBuilder
    private var savedMark: some View {
        if display.isSaved {
            Image(systemName: "bookmark.fill")
                .resizable()
                .scaledToFit()
                .frame(width: savedMarkSize, height: savedMarkSize)
                .foregroundStyle(Palette.accent)
                .padding(.trailing, Space.xs)
        }
    }

    /// 오른쪽: 지표 또는 시각. placeholder면 값이 없어도 한 줄 자리를 지킨다(AX 두 줄 머리).
    @ViewBuilder
    private func trailingView(placeholder: Bool) -> some View {
        switch display.trailing {
        case .metric(let parts):
            MetricLabel(parts: parts)
        case .text(let text):
            Text(text)
                .font(Typo.meta)
                .foregroundStyle(Palette.ink3)
                .lineLimit(1)
        case .empty:
            if placeholder {
                Text(" ")
                    .font(Typo.meta)
                    .lineLimit(1)
            }
        }
    }
}

/// 목록 지표: lead(meta ink2) + value. 늘어난 숫자(github)는 accent semibold. 두 Text를 HStack으로 둔다.
private struct MetricLabel: View {
    let parts: MetricParts

    var body: some View {
        HStack(spacing: 3) {
            if let lead = parts.lead {
                Text(lead)
                    .font(Typo.meta)
                    .foregroundStyle(Palette.ink2)
            }
            Text(parts.value)
                .font(parts.emphasized ? Typo.meta.weight(.semibold) : Typo.meta)
                .foregroundStyle(parts.emphasized ? Palette.accent : Palette.ink2)
                .contentTransition(.numericText())
        }
        .lineLimit(1)
    }
}

/// 브리핑 항목 저장본의 표시. SourceMark와 같은 옅은 면 타일(accent)에 sunrise.
private struct BriefingMark: View {
    private let size: CGFloat
    @ScaledMetric(relativeTo: .footnote) private var scale: CGFloat = 1
    @Environment(\.colorScheme) private var colorScheme

    init(size: CGFloat) {
        self.size = size
    }

    var body: some View {
        let side = size * scale
        Image(systemName: "sunrise")
            .resizable()
            .scaledToFit()
            .frame(width: side * 0.55, height: side * 0.55)
            .foregroundStyle(Palette.accent)
            .frame(width: side, height: side)
            .background(Palette.accent.opacity(colorScheme == .dark ? 0.18 : 0.12),
                        in: RoundedRectangle(cornerRadius: side * 0.28, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// 줄 글 도우미(이 파일 안에서만)
private enum RowText {
    /// "12월 6일 저장"
    static func savedOn(_ date: Date) -> String {
        TimeText.monthDay(TimeText.kstDay(date)) + " 저장"
    }

    /// 설명 generatedAt → "12월 4일 정리". 읽지 못하면 nil.
    static func explainedOn(_ raw: String?) -> String? {
        guard let date = TimeText.date(raw) else { return nil }
        return TimeText.monthDay(TimeText.kstDay(date)) + " 정리"
    }

    /// 올라온 시각(상대). 모르면 빈 칸.
    static func timeTrailing(_ publishedAt: String?) -> RowDisplay.Trailing {
        let text = TimeText.relative(publishedAt)
        return text.isEmpty ? .empty : .text(text)
    }

    /// 설명의 출처: source 필드, 없으면 id 앞부분("github:owner/repo" → "github")
    static func source(of ex: Explanation) -> String {
        if let source = Clean.text(ex.source) { return source }
        if let colon = ex.id.firstIndex(of: ":") { return String(ex.id[..<colon]) }
        return ""
    }

    /// 설명에 이름이 없을 때 id에서 짧은 이름("github:owner/repo" → "repo")
    static func name(of ex: Explanation) -> String {
        if let name = Clean.text(ex.name) { return name }
        var rest = Substring(ex.id)
        if let colon = rest.firstIndex(of: ":") { rest = rest[rest.index(after: colon)...] }
        if let slash = rest.lastIndex(of: "/") { rest = rest[rest.index(after: slash)...] }
        return String(rest)
    }

    static func pastDisplay(_ ex: Explanation, isSaved: Bool) -> RowDisplay {
        let sourceKey = Self.source(of: ex)
        let shortName = Self.name(of: ex)
        let mainLine = Clean.text(ex.oneLine).map(Clean.trimPeriod) ?? shortName
        let end: RowDisplay.Trailing
        if let on = Self.explainedOn(ex.generatedAt) {
            end = .text(on)
        } else {
            end = .empty
        }
        return RowDisplay(mark: .source(sourceKey),
                          sourceLabel: SourceStyle.label(sourceKey),
                          status: nil,
                          main: mainLine,
                          secondary: shortName == mainLine ? nil : shortName,
                          trailing: end,
                          isSaved: isSaved)
    }

    /// 저장함 줄: 주인공 = oneLine 또는 summary(없으면 이름), 보조 = 이름(주인공과 다를 때).
    static func savedDisplay(_ entry: SavedEntry) -> RowDisplay {
        let end = RowDisplay.Trailing.text(Self.savedOn(entry.savedAt))
        switch entry.kind {
        case .briefingItem:
            let sectionTitle: String? = entry.briefingSection?.title
            let label = ["아침 브리핑", sectionTitle].compactMap { $0 }.joined(separator: " · ")
            let itemName = Clean.text(entry.pick?.name) ?? Clean.text(entry.note?.name) ?? ""
            let mainLine = Clean.text(entry.pick?.summary) ?? itemName
            return RowDisplay(mark: .briefing, sourceLabel: label, status: nil, main: mainLine,
                              secondary: itemName == mainLine ? nil : itemName, trailing: end, isSaved: false)
        case .feedItem:
            if let item = entry.item {
                let mainLine = ItemText.main(item, entry.explanation)
                let itemName = ItemText.name(item, entry.explanation)
                return RowDisplay(mark: .source(item.source),
                                  sourceLabel: SourceStyle.label(item.source, publisher: item.publisher),
                                  status: nil, main: mainLine,
                                  secondary: itemName == mainLine ? nil : itemName, trailing: end, isSaved: false)
            }
            if let ex = entry.explanation {
                var display = Self.pastDisplay(ex, isSaved: false)
                display.trailing = end
                return display
            }
            return RowDisplay(mark: .source(""), sourceLabel: "", status: nil, main: entry.id,
                              secondary: nil, trailing: end, isSaved: false)
        }
    }
}

// MARK: - BriefRow

/// 써 볼 것·지켜볼 것·참고할 것·참고 목록이 모두 같은 모양(D-1-1).
/// 이름 rowMain 1줄 / 4 / 미리 보기 rowSub 2줄(AX 3줄) + 오른쪽 갈매기. 위아래 안쪽 14.
struct BriefRow: View {
    private let title: String
    private let preview: String
    private let trailingNote: String?
    private let isSelected: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    /// trailingNote: 갈매기 앞의 작은 글(meta ink3). 없으면 갈매기만.
    init(title: String, preview: String, trailingNote: String? = nil, isSelected: Bool = false) {
        self.title = title
        self.preview = preview
        self.trailingNote = trailingNote
        self.isSelected = isSelected
    }

    private var large: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        HStack(alignment: .center, spacing: Space.m) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(title)
                    .font(Typo.rowMain)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1, reservesSpace: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(preview.isEmpty ? " " : preview)
                    .font(Typo.rowSub)
                    .foregroundStyle(Palette.ink2)
                    .lineLimit(large ? 3 : 2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let trailingNote {
                Text(trailingNote)
                    .font(Typo.meta)
                    .foregroundStyle(Palette.ink3)
                    .lineLimit(1)
                    .fixedSize()
            }
            if !large {
                Image(systemName: "chevron.right")
                    .font(Typo.meta)
                    .foregroundStyle(Palette.ink3)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 14)
        .screenGutter()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                    .fill(Palette.accentSoft)
                    .padding(.horizontal, Space.s)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - HeadlineItem

/// 브리핑 핵심 정리 한 줄(D-1 ③). index는 0부터(화면에는 index + 1).
/// 리드 bodyLede ink + 나머지 body ink2를 한 글로, 접힘 3줄 예약(AX 5줄), 펼침은 제한 없음. 글자 크기는 같다.
/// 줄 전체를 누르면 toggle(Motion.disclose로 감쌈), 꾹 누르면 "문단 복사".
struct HeadlineItem: View {
    private let index: Int
    private let paragraph: String
    private let isExpanded: Bool
    private let isHighlighted: Bool
    private let toggle: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .headline) private var numberWidth: CGFloat = 20

    init(index: Int, paragraph: String, isExpanded: Bool, isHighlighted: Bool, toggle: @escaping () -> Void) {
        self.index = index
        self.paragraph = paragraph
        self.isExpanded = isExpanded
        self.isHighlighted = isHighlighted
        self.toggle = toggle
    }

    private var large: Bool { typeSize.isAccessibilitySize }

    private var collapsedLines: Int { large ? 5 : 3 }

    var body: some View {
        Button {
            withAnimation(reduceMotion ? nil : Motion.disclose) {
                toggle()
            }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                Text(String(index + 1))
                    .font(Typo.numeral)
                    .foregroundStyle(Palette.accent)
                    .frame(width: numberWidth, alignment: .leading)
                Text(BriefingText.attributed(paragraph, lede: Palette.ink, rest: Palette.ink2,
                                             ledeFont: Typo.bodyLede, restFont: Typo.body))
                    .lineSpacing(4)
                    .lineLimit(isExpanded ? 100 : collapsedLines, reservesSpace: !isExpanded)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !large {
                    Image(systemName: "chevron.down")
                        .font(Typo.meta)
                        .foregroundStyle(Palette.ink3)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, Space.m)
            .screenGutter()
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .highlighted(isHighlighted)
        .contextMenu {
            Button {
                UIPasteboard.general.string = paragraph
            } label: {
                Label("문단 복사", systemImage: "doc.on.doc")
            }
        }
        .accessibilityLabel(accessibilityText)
        .accessibilityValue(stateText)
        .accessibilityHint(actionText)
    }

    /// 누르면 하는 일(D-10 동작 "펼치기"). 펼친 줄은 다시 누르면 접힌다.
    private var actionText: String {
        isExpanded ? "접기" : "펼치기"
    }

    /// "1번, <문단>"
    private var accessibilityText: String {
        "\(index + 1)번, \(paragraph)"
    }

    /// 접힘 / 펼침
    private var stateText: String {
        isExpanded ? "펼침" : "접힘"
    }
}

// MARK: - TopicRow

/// 추세 줄(D-4 ③): 왼쪽 이름 / 4 / 문장 · 가운데 Sparkline 72×28 · 오른쪽 "25" + "건"(폭 52).
/// 최소 높이 64, 위아래 12. AX에서는 그래프를 숨기고 건수를 이름 줄 끝으로 옮긴다.
struct TopicRow: View {
    private let topic: Topic
    private let isSelected: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .headline) private var countWidth: CGFloat = 52
    @ScaledMetric(relativeTo: .headline) private var minHeight: CGFloat = 64

    init(topic: Topic, isSelected: Bool = false) {
        self.topic = topic
        self.isSelected = isSelected
    }

    private var large: Bool { typeSize.isAccessibilitySize }

    private var trend: TopicTrend { TopicMath.trend(topic) }

    private var rising: Bool {
        if case .up = trend { return true }
        return false
    }

    private var hasHistory: Bool {
        if case .noHistory = trend { return false }
        return true
    }

    /// 늘었음 = arrow.up.right, 줄었음 = arrow.down.right, 비슷함 = equal, 기록 하루 = 없음
    private var trendSymbol: String? {
        switch trend {
        case .up: return "arrow.up.right"
        case .down: return "arrow.down.right"
        case .flat: return "equal"
        case .noHistory: return nil
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: Space.m) {
            VStack(alignment: .leading, spacing: Space.xs) {
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    Text(topic.name)
                        .font(Typo.rowMain)
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                    if large {
                        Spacer(minLength: Space.s)
                        count
                    }
                }
                sentence
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !large && hasHistory {
                Sparkline(values: topic.series.map { $0.value }, emphasized: rising)
                    .frame(width: 72, height: 28)
            }
            if !large {
                count
                    .frame(width: countWidth, alignment: .trailing)
            }
        }
        .frame(minHeight: minHeight)
        .padding(.vertical, Space.m)
        .screenGutter()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                    .fill(Palette.accentSoft)
                    .padding(.horizontal, Space.s)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// "로컬·오픈 모델, 평소보다 4건 많아요, 오늘 25건, 평소 21건"(D-10 그래프 요약과 같은 정보). 기록이 하루뿐이면 평소는 뺀다.
    private var accessibilityText: String {
        var text = "\(topic.name), \(TopicMath.sentence(topic)), 오늘 \(topic.today)건"
        if hasHistory, let usual = TopicMath.usual(topic) {
            text += ", 평소 \(usual)건"
        }
        return text
    }

    private var sentence: some View {
        HStack(spacing: Space.xs) {
            if let symbol = trendSymbol {
                Image(systemName: symbol)
            }
            Text(TopicMath.sentence(topic))
                .lineLimit(1)
        }
        .font(Typo.rowSub)
        .foregroundStyle(rising ? Palette.accent : Palette.ink2)
    }

    private var count: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(String(topic.today))
                .font(Typo.numeral)
                .foregroundStyle(Palette.ink)
                .contentTransition(.numericText(value: Double(topic.today)))
            Text("건")
                .font(Typo.fine)
                .foregroundStyle(Palette.ink3)
        }
        .lineLimit(1)
        .fixedSize()
    }
}

// MARK: - Sparkline

/// 작은 그래프(D-4). 세로 눈금은 줄마다 0…그 줄 최댓값. 선 1.5pt(늘었음 accent, 그 밖 ink3), 마지막 점 4pt, 면 채움 없음.
/// 점 1개면 가운데 짧은 선. 장식이라 VoiceOver에서 숨기고 줄 라벨이 대신 읽는다.
struct Sparkline: View {
    private let values: [Int]
    private let emphasized: Bool

    init(values: [Int], emphasized: Bool) {
        self.values = values
        self.emphasized = emphasized
    }

    var body: some View {
        let color = emphasized ? Palette.accent : Palette.ink3
        ZStack {
            SparkShape(values: values, part: .line)
                .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            SparkShape(values: values, part: .dot)
                .fill(color)
        }
        .accessibilityHidden(true)
    }
}

private struct SparkShape: Shape {
    enum Part {
        case line, dot
    }

    let values: [Int]
    let part: Part

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard !values.isEmpty else { return path }
        let area = rect.insetBy(dx: 2, dy: 2)
        let top = max(values.max() ?? 0, 0)

        func y(_ value: Int) -> CGFloat {
            guard top > 0 else { return area.maxY }
            return area.maxY - area.height * CGFloat(max(value, 0)) / CGFloat(top)
        }

        var points: [CGPoint] = []
        if values.count == 1 {
            let py = y(values[0])
            points = [CGPoint(x: area.midX - 6, y: py), CGPoint(x: area.midX + 6, y: py)]
        } else {
            let step = area.width / CGFloat(values.count - 1)
            for (i, value) in values.enumerated() {
                points.append(CGPoint(x: area.minX + step * CGFloat(i), y: y(value)))
            }
        }

        switch part {
        case .line:
            path.addLines(points)
        case .dot:
            if let last = points.last {
                path.addEllipse(in: CGRect(x: last.x - 2, y: last.y - 2, width: 4, height: 4))
            }
        }
        return path
    }
}
