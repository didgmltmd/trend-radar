import SwiftUI

// 소식 줄(명세 D-2-1 FeedRow, D-5 SavedRow)과 그 뼈대(RowDisplay·RowLayout·MetricLabel), 받는 중 자리(FeedRowSkeleton).
// Rows.swift에서 옮겼다(가독성 명세 2-6). 이후 소식 묶음(N)이 고친다.
// 모든 줄은 좌우 여백(screenGutter)을 스스로 넣고, 고른 줄·누른 줄 바탕은 모서리 12·좌우 8 들임이다.
// 화면은 줄을 가장자리까지 붙여 두고 줄 사이에 Hairline().screenGutter()를 둔다.
// 글 줄은 lineLimit(n)으로 상한만 두고 자리를 예약하지 않는다(자연 높이). 한 줄짜리 제목 아래에 빈 줄이 생기지 않아
// 제목과 보조 줄이 붙어 있고, 줄마다 위아래 안쪽 여백(12)은 같다. 높이를 고정하는 것은 내용이 한 칸에서 갈아 끼워지는
// 머리 줄(지표·시각·빈 칸, 최소 22)뿐이다.
// 받는 중 자리(스켈레톤)는 줄과 같은 파일에 둔다. 줄 모양을 바꾸면 스켈레톤도 같은 글자 스타일·줄 수·안쪽 여백으로 맞춘다.

// MARK: - FeedRow

enum FeedRowTrailing {
    case metric                 // 지표(없으면 올라온 시각)
    case time                   // 올라온 시각(TimeText.relative)
    case saved(Date)            // "12월 6일 저장"
    case explainedAt(String)    // 설명 generatedAt → "12월 4일 정리"
}

/// 소식·검색·주제 상세 공용 줄. 머리(출처 · 상태 | 지표) / 주인공 한국어 최대 2줄 / 보조 최대 1줄.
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

    /// X 글(소식 탭 X 구간). 머리 = X | 반응 수("좋아요 1,234 · 리포스트 56", 숫자만 크게),
    /// 주인공 = 한국어 한 줄 요약, 보조 = 작성자 · @계정 · 올린 시각.
    /// 요약이 없으면 같은 자리·같은 크기에 "이 글은 한국어 요약이 없어요"(ink3). 원문 전문은 앱에 없다.
    /// 작성자를 모르면 보조 줄에는 올린 시각만, 둘 다 없으면 보조 줄을 그리지 않는다.
    init(post: XPost, isSelected: Bool = false) {
        let summary = XText.summary(post)
        let time = TimeText.relative(post.createdAt)
        let end: RowDisplay.Trailing
        if let parts = XText.reactionParts(post) {
            end = .metric(parts)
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
        self.isSelected = isSelected
    }

    var body: some View {
        RowLayout(display: display, isSelected: isSelected)
    }
}

/// FeedRow를 누를 수 있게 감싼 것: 누르면 기술 카드(open(.item, origin: 이 칸)), 꾹 누르면 저장·원문 열기(X 글 주소면 앱 안 X 글 보기)·공유.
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

/// X 글 줄을 누를 수 있게 감싼 것: 누르면 앱 안 X 글 화면(Route.xPost → XPostView, 본문·번역·사진)을 이 칸 규칙대로 연다
/// (아이패드 왼쪽 칸이면 오른쪽 칸에). X 앱·사파리로 넘기지 않는다. 꾹 누르면 "공유". 저장은 피드 항목만 된다.
struct XRowButton: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.navOrigin) private var origin
    @Environment(\.appTab) private var tab
    private let post: XPost

    init(post: XPost) {
        self.post = post
    }

    private var route: Route {
        .xPost(XPostRef(post: post))
    }

    var body: some View {
        Button {
            model.open(route, origin: origin)
        } label: {
            FeedRow(post: post, isSelected: model.isSelected(route, in: tab))
        }
        .buttonStyle(RowPressStyle())
        .contextMenu {
            if let raw = Clean.text(post.url), let url = URL(string: raw) {
                ShareLink(item: url) {
                    Label("공유", systemImage: "square.and.arrow.up")
                }
            }
        }
    }
}

/// 꾹 누르기 메뉴(D-2-1): "저장"/"저장 취소" · "원문 열기"(주소가 X 글이면 앱 안 "X 글 보기", LinkRouting.menuTitle) · "공유"
struct FeedRowMenu: ViewModifier {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bookmarks: Bookmarks
    @Environment(\.navOrigin) private var origin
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
                model.openURL(item.url, origin: origin)
            } label: {
                Label(LinkRouting.menuTitle(item.url), systemImage: LinkRouting.menuSymbol(item.url))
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

/// 저장함 줄(D-5). FeedRow 뼈대: 머리(표시 + 출처 | "12월 6일 저장") / 주인공 최대 2줄 / 보조 최대 1줄(없으면 그리지 않음).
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

/// 줄 뼈대(가독성 명세 3-3): 위아래 12 / 머리(최소 22 = 지표 숫자 줄 높이) / 6 / 주인공 rowMain 최대 2줄(AX 3줄)
/// / 2 / 보조 rowSub 최대 1줄(AX 2줄). 주인공·보조는 자리를 예약하지 않는다(자연 높이, 보조가 없으면 그 줄과 위 2를 뺀다).
/// 머리 높이는 지표·시각·빈 칸 어느 경우에도 같다(지표는 늘 머리 첫 줄 오른쪽, 숫자 기준선 맞춤).
/// 큰 글씨(AX)는 머리 두 줄이고 둘째 줄도 숫자 한 줄 높이를 예약한다.
/// 받는 중 자리(FeedRowSkeleton)가 같은 치수(흔한 모양: 주인공 2줄 + 보조 1줄)를 쓴다. 여기 치수를 바꾸면 스켈레톤도 함께 바꾼다.
private struct RowLayout: View {
    private let display: RowDisplay
    private let isSelected: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .headline) private var headMinHeight: CGFloat = 22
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
                .lineLimit(large ? 3 : 2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 6)
            if hasSecondary {
                secondaryLine
                    .padding(.top, 2)
            }
        }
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
        .accessibilityLabel(display.accessibilityText)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// 보조 글(빈 글은 없는 것으로 본다)
    private var secondaryText: String? {
        guard let text = display.secondary, !text.isEmpty else { return nil }
        return text
    }

    /// 보조 줄을 그릴지: 보조 글이나 끝 글 중 하나라도 있을 때만(빈 줄을 예약하지 않는다)
    private var hasSecondary: Bool {
        secondaryText != nil || display.secondaryTail != nil
    }

    /// 보조 줄(rowSub ink2, 최대 1줄 · 큰 글씨 최대 2줄). 끝 글(secondaryTail)이 있으면 앞 글만 줄이고 끝 글은 늘 보인다.
    @ViewBuilder
    private var secondaryLine: some View {
        if let tail = display.secondaryTail {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                if let secondary = secondaryText {
                    Text(secondary)
                        .lineLimit(large ? 2 : 1)
                        .multilineTextAlignment(.leading)
                }
                Text(secondaryText == nil ? tail : " · " + tail)
                    .lineLimit(1)
                    .fixedSize()
                    .layoutPriority(1)
                Spacer(minLength: 0)
            }
            .font(Typo.rowSub)
            .foregroundStyle(Palette.ink2)
        } else {
            Text(secondaryText ?? "")
                .font(Typo.rowSub)
                .foregroundStyle(Palette.ink2)
                .lineLimit(large ? 2 : 1)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// 머리 줄. 기본 = 한 줄(가운데 맞춤, 최소 22). 큰 글씨(AX)에서는 늘 두 줄(1줄 = 표시 + 출처 · 상태,
    /// 2줄 = 지표)이고, 2줄은 값이 시각이든 없든 숫자(numeral) 한 줄 높이를 예약한다.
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
                ZStack(alignment: .leading) {
                    Text(" ")
                        .font(Typo.numeral)
                        .lineLimit(1)
                        .hidden()
                        .accessibilityHidden(true)
                    trailingView
                }
            }
        } else {
            HStack(alignment: .center, spacing: 0) {
                mark
                    .padding(.trailing, 6)
                sourceAndStatus
                Spacer(minLength: Space.s)
                savedMark
                trailingView
                    .fixedSize()
                    .layoutPriority(1)
            }
            .frame(minHeight: headMinHeight)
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

    /// 오른쪽: 지표(숫자 모양) 또는 시각·저장 날짜·"12월 4일 정리"(meta ink3, 강조할 숫자가 아님). 없으면 비운다.
    /// 높이는 머리(최소 22, AX는 숫자 한 줄 예약)가 지킨다.
    @ViewBuilder
    private var trailingView: some View {
        switch display.trailing {
        case .metric(let parts):
            MetricLabel(parts: parts)
        case .text(let text):
            Text(text)
                .font(Typo.meta)
                .foregroundStyle(Palette.ink3)
                .lineLimit(1)
        case .empty:
            EmptyView()
        }
    }
}

/// 목록 지표(가독성 명세 3-3): lead(meta ink3) + value(numeral 17 둥근 굵은 숫자) + suffix(meta ink3).
/// 값은 늘어난 별(강조)만 accent, 그 밖은 ink2 — 한 줄의 주인공(한국어 줄, 17 semibold ink)과 무게를 다투지 않게.
/// Text + Text 대신 HStack으로 둔다. 숫자 기준선에 맞춘다.
private struct MetricLabel: View {
    let parts: MetricParts

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            if let lead = parts.lead {
                Text(lead)
                    .font(Typo.meta)
                    .foregroundStyle(Palette.ink3)
            }
            Text(parts.value)
                .font(Typo.numeral)
                .foregroundStyle(parts.emphasized ? Palette.accent : Palette.ink2)
                .contentTransition(.numericText())
            if let suffix = parts.suffix {
                Text(suffix)
                    .font(Typo.meta)
                    .foregroundStyle(Palette.ink3)
            }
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
        let mainLine = Clean.oneLine(ex.oneLine) ?? shortName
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

// MARK: - 스켈레톤

/// FeedRow 한 줄 자리(가독성 명세 2-3, 3-3). RowLayout과 같은 치수:
///   머리 = 기본 최소 22(@ScaledMetric .headline, RowLayout headMinHeight) /
///          AX 두 줄 = [eyebrowStrong 1줄, 최소 18(출처 타일)] 2 [numeral 1줄(RowLayout이 숫자 한 줄을 예약)]
///   6 / 주인공 rowMain 2줄(AX 3줄) / 2 / 보조 rowSub 1줄(AX 2줄), 위아래 12.
/// 줄은 자연 높이라 받은 뒤 높이가 글 길이에 따라 다르다. 스켈레톤은 가장 흔한 모양(주인공 상한 줄 수 + 보조 한 줄)을 그린다.
/// SkeletonRows(.feedRow)·TopicDetailSkeleton이 부른다.
struct FeedRowSkeleton: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .footnote) private var markSide: CGFloat = 18
    @ScaledMetric(relativeTo: .headline) private var headMinHeight: CGFloat = 22

    init() {}

    private var large: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            SkeletonText(font: Typo.rowMain, lines: large ? 3 : 2, widths: [.fraction(1), .fraction(0.8)])
                .padding(.top, 6)
            SkeletonText(font: Typo.rowSub, lines: large ? 2 : 1, widths: [.fraction(0.55)])
                .padding(.top, 2)
        }
        .padding(.vertical, Space.m)
        .screenGutter()
    }

    @ViewBuilder
    private var header: some View {
        if large {
            VStack(alignment: .leading, spacing: 2) {
                SkeletonText(font: Typo.eyebrowStrong, lines: 1, widths: [.fraction(0.4)])
                    .frame(minHeight: markSide)
                SkeletonText(font: Typo.numeral, lines: 1, widths: [.fraction(0.3)])
            }
        } else {
            SkeletonText(font: Typo.eyebrowStrong, lines: 1, widths: [.fraction(0.4)])
                .frame(minHeight: headMinHeight)
        }
    }
}
