import SwiftUI

// 소식 줄(명세 D-2-1 FeedRow, D-5 SavedRow)과 그 뼈대(RowDisplay·RowLayout), 받는 중 자리(FeedRowSkeleton).
// 개편 v3(명세 4장 소식): 줄 = 출처 타일(40) + 굵은 이름 + 한국어 한 줄(회색, 최대 2줄) + 출처·상태 작은 줄 | 오른쪽 지표(굴러가는 숫자).
// '오늘 처음'은 이름 옆 signal 점, 방금 새로고침으로 들어온 줄은 그 점이 잠깐 맥박 친다(I12, 환경 freshNewsIDs).
// 누르면 0.97 눌림(I2, PressScale), 꾹 누르면 미리보기 + 저장·원문·공유(I3), 오른쪽으로 밀면 저장(I4, 북마크가 탭바 저장함으로 날아감).
// 모든 줄은 좌우 여백(screenGutter)을 스스로 넣는다. 화면은 줄을 가장자리까지 붙여 두고 줄 사이에 Hairline().screenGutter()를 둔다.
// 글 줄은 lineLimit(n)으로 상한만 두고 자리를 예약하지 않는다(자연 높이).
// 받는 중 자리(스켈레톤)는 줄과 같은 파일에 둔다. 줄 모양을 바꾸면 스켈레톤도 같은 치수로 맞춘다.

// MARK: - FeedRow

enum FeedRowTrailing {
    case metric                 // 지표(없으면 올라온 시각)
    case time                   // 올라온 시각(TimeText.relative)
    case saved(Date)            // "12월 6일 저장"
    case explainedAt(String)    // 설명 generatedAt → "12월 4일 정리"
}

/// 소식·검색·주제 상세 공용 줄.
struct FeedRow: View {
    private let display: RowDisplay
    private let isSelected: Bool

    init(item: TrendItem, ex: Explanation?, status: ItemStatus?, trailing: FeedRowTrailing, isSaved: Bool,
         isSelected: Bool = false, fresh: Bool = false) {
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
        let name = ItemText.name(item, ex)
        let main = ItemText.main(item, ex)
        display = RowDisplay(mark: .source(item.source),
                             sourceLabel: SourceStyle.label(item.source, publisher: item.publisher),
                             status: status,
                             title: name,
                             subtitle: main != name ? main : ItemText.secondary(item, ex),
                             trailing: end,
                             isSaved: isSaved,
                             fresh: fresh)
        self.isSelected = isSelected
    }

    /// 피드에 없는 지난 설명(검색 '지난 설명' 묶음). 이름 / 한 줄 설명 / 출처 | "12월 4일 정리".
    init(past ex: Explanation, isSaved: Bool, isSelected: Bool = false) {
        display = RowText.pastDisplay(ex, isSaved: isSaved)
        self.isSelected = isSelected
    }

    /// X 글(소식 탭 X 구간). 이름 자리 = 작성자 · @계정, 한국어 줄 = 한 줄 요약(없으면 안내 문장 ink3),
    /// 작은 줄 = X · 올린 시각, 오른쪽 = 좋아요 수.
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
                             title: XText.author(post) ?? SourceStyle.label("x"),
                             subtitle: summary ?? XText.noSummary,
                             trailing: end,
                             isSaved: false,
                             metaTail: time.isEmpty ? nil : time,
                             subtitleMuted: summary == nil)
        self.isSelected = isSelected
    }

    var body: some View {
        RowLayout(display: display, isSelected: isSelected)
    }
}

/// FeedRow를 누를 수 있게 감싼 것: 누르면 기술 카드(open(.item, origin: 이 칸)), 꾹 누르면 미리보기 + 저장·원문 열기·공유,
/// 오른쪽으로 밀면 저장/저장 취소. 새로 저장되면 줄의 출처 타일 자리에서 탭바 저장함으로 북마크가 날아간다(I4).
/// 저장 표시·고른 줄 표시·상태("오늘 처음"/"N일째")를 모델에서 읽는다. 소식·검색·주제 상세가 같이 쓴다.
struct FeedRowButton: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bookmarks: Bookmarks
    @EnvironmentObject private var shell: ShellState
    @Environment(\.navOrigin) private var origin
    @Environment(\.appTab) private var tab
    @Environment(\.freshNewsIDs) private var freshIDs
    @State private var frame = RowFrameBox()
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
        let status = model.snapshot.status(of: item)
        let saved = bookmarks.contains(id: item.id)
        Button {
            // 밀어서 저장·구간 넘기기 직후의 손 떼기는 누르기가 아니다
            guard !PanTapGuard.suppressesTap else { return }
            model.open(route, origin: origin)
        } label: {
            FeedRow(item: item, ex: ex, status: status, trailing: trailing, isSaved: saved,
                    isSelected: model.isSelected(route, in: tab), fresh: freshIDs.contains(item.id))
        }
        .buttonStyle(PressScale())
        // ZOOM: zoomSource(id:) — 작업자 C의 줌 전환(I5) 출발점은 여기(Button 바로 뒤)에 .zoomSource(id: item.id)로 붙인다.
        .feedRowMenu(item: item, ex: ex, status: status) {
            toggleSave(ex, afterMenu: true)
        }
        .swipeToSave(saved: saved) {
            toggleSave(ex, afterMenu: false)
        }
        .trackFrame(frame)
    }

    /// 저장 ↔ 저장 취소. 새로 저장하면 줄의 출처 타일 자리에서 북마크를 날린다(꾹 누르기 메뉴는 메뉴가 닫힌 뒤에).
    /// 도착하면 탭바가 저장함 아이콘을 통통 튀기고 성공 햅틱을 낸다(ShellState).
    private func toggleSave(_ ex: Explanation?, afterMenu: Bool) {
        let wasSaved = bookmarks.contains(id: item.id)
        bookmarks.toggle(Bookmarks.entry(item: item, ex: ex, snapshot: model.snapshot))
        guard !wasSaved else { return }
        let shell = shell
        let box = frame
        if afterMenu {
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 380_000_000)
                shell.launchSaveFlight(from: Self.flightStart(box.rect))
            }
        } else {
            shell.launchSaveFlight(from: Self.flightStart(box.rect))
        }
    }

    /// 출처 타일 가운데(줄 왼쪽 여백 + 타일 반, 위 여백 + 타일 반)
    private static func flightStart(_ rect: CGRect) -> CGPoint {
        CGPoint(x: rect.minX + Space.gutter + 20, y: rect.minY + RowMetrics.vertical + 20)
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
            // 구간 넘기기(가로 끌기) 직후의 손 떼기는 누르기가 아니다
            guard !PanTapGuard.suppressesTap else { return }
            model.open(route, origin: origin)
        } label: {
            FeedRow(post: post, isSelected: model.isSelected(route, in: tab))
        }
        .buttonStyle(PressScale())
        .contextMenu {
            if let raw = Clean.text(post.url), let url = URL(string: raw) {
                ShareLink(item: url) {
                    Label("공유", systemImage: "square.and.arrow.up")
                }
            }
        }
    }
}

/// 꾹 누르기(I3, D-2-1): 미리보기(출처·이름·한 줄 설명·설명·지표 칸) + "저장"/"저장 취소" ·
/// "원문 열기"(주소가 X 글이면 앱 안 "X 글 보기", LinkRouting.menuTitle) · "공유"
struct FeedRowMenu: ViewModifier {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bookmarks: Bookmarks
    @Environment(\.navOrigin) private var origin
    private let item: TrendItem
    private let ex: Explanation?
    private let status: ItemStatus?
    private let toggle: () -> Void

    init(item: TrendItem, ex: Explanation?, status: ItemStatus?, toggle: @escaping () -> Void) {
        self.item = item
        self.ex = ex
        self.status = status
        self.toggle = toggle
    }

    func body(content: Content) -> some View {
        content.contextMenu {
            Button {
                toggle()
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
        } preview: {
            let name = ItemText.name(item, ex)
            let line = ItemText.main(item, ex)
            RowPreviewCard(source: item.source,
                           sourceLabel: SourceStyle.label(item.source, publisher: item.publisher),
                           name: name,
                           line: line == name ? nil : line,
                           what: Clean.text(ex?.what),
                           stats: MetricText.stats(item, status: status))
        }
    }
}

extension View {
    func feedRowMenu(item: TrendItem, ex: Explanation?, status: ItemStatus?, toggle: @escaping () -> Void) -> some View {
        modifier(FeedRowMenu(item: item, ex: ex, status: status, toggle: toggle))
    }
}

// MARK: - SavedRow

/// 저장함 줄(D-5). FeedRow 뼈대: 표시 타일 | 이름 / 한 줄 설명 / 출처 | "12월 6일 저장".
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

/// 줄 치수(스켈레톤·저장 비행 출발점도 같은 값)
enum RowMetrics {
    /// 줄 위아래 안쪽 여백
    static let vertical: CGFloat = 14
    /// 출처 타일 한 변
    static let tile: CGFloat = 40
}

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
    /// 굵은 이름
    var title: String
    /// 한국어 한 줄(회색). 이름과 같으면 nil
    var subtitle: String?
    var trailing: Trailing
    var isSaved: Bool
    /// 작은 줄 끝에 붙일 짧은 글(X 글의 올린 시각)
    var metaTail: String? = nil
    /// 한국어 줄 자리에 내용 대신 안내 문장이 들어갔을 때(ink3)
    var subtitleMuted: Bool = false
    /// 방금 새로고침으로 들어온 줄(신호점이 잠깐 맥박)
    var fresh: Bool = false

    /// VoiceOver 읽는 순서: 이름 → 한 줄 설명 → 출처 → 상태 → (시각) → 지표(→ 저장됨)
    var accessibilityText: String {
        var parts: [String] = [title]
        if let subtitle { parts.append(subtitle) }
        parts.append(sourceLabel)
        if let status { parts.append(status.text) }
        if let metaTail { parts.append(metaTail) }
        switch trailing {
        case .metric(let metric): parts.append(Self.spoken(metric))
        case .text(let text): parts.append(text)
        case .empty: break
        }
        if fresh { parts.append("새로 들어옴") }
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

/// 줄 뼈대: 위아래 14 / [타일 40] 12 [이름 rowMain 최대 2줄 / 2 / 한국어 rowSub ink2 최대 2줄 / 4 / 출처·상태 eyebrow ink3 1줄]
/// 8 [오른쪽 지표(위 숫자 numeral, 아래 앞 낱말 fine)]. 큰 글씨(AX)에서는 지표가 오른쪽 칸 대신 글 아래 줄로 내려간다.
/// 받는 중 자리(FeedRowSkeleton)가 같은 치수를 쓴다. 여기 치수를 바꾸면 스켈레톤도 함께 바꾼다.
private struct RowLayout: View {
    private let display: RowDisplay
    private let isSelected: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .footnote) private var savedMarkSize: CGFloat = 10

    init(display: RowDisplay, isSelected: Bool) {
        self.display = display
        self.isSelected = isSelected
    }

    private var large: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        HStack(alignment: .top, spacing: Space.m) {
            mark
            VStack(alignment: .leading, spacing: 0) {
                titleLine
                if let subtitle = display.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(Typo.rowSub)
                        .foregroundStyle(display.subtitleMuted ? Palette.ink3 : Palette.ink2)
                        .lineLimit(large ? 4 : 2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 2)
                }
                metaLine
                    .padding(.top, Space.xs)
                if large, hasTrailing {
                    trailingView
                        .padding(.top, Space.xs)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !large, hasTrailing {
                trailingView
                    .fixedSize()
                    .padding(.leading, Space.xs)
            }
        }
        .padding(.vertical, RowMetrics.vertical)
        .screenGutter()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: Radius.tile, style: .continuous)
                    .fill(Palette.accentSoft)
                    .padding(.horizontal, Space.s)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(display.accessibilityText)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var hasTrailing: Bool {
        if case .empty = display.trailing { return false }
        return true
    }

    @ViewBuilder
    private var mark: some View {
        switch display.mark {
        case .source(let source):
            NewsSourceTile(source: source, size: RowMetrics.tile)
        case .briefing:
            BriefingMark(size: RowMetrics.tile)
        }
    }

    /// 굵은 이름 + ('오늘 처음'이면) signal 점. 방금 들어온 줄이면 점이 맥박 친다(Blip).
    private var titleLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(display.title)
                .font(Typo.rowMain)
                .foregroundStyle(Palette.ink)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .layoutPriority(1)
            newMark
        }
    }

    @ViewBuilder
    private var newMark: some View {
        if display.fresh {
            Blip(size: 7)
                .alignmentGuide(.firstTextBaseline) { d in d.height / 2 + 5 }
                .transition(.opacity)
        } else if display.status == .newToday {
            Circle()
                .fill(Palette.signal)
                .frame(width: 6, height: 6)
                .alignmentGuide(.firstTextBaseline) { d in d.height / 2 + 5 }
                .accessibilityHidden(true)
        }
    }

    /// 출처 이름 · 상태("오늘 처음" signal semibold / "4일째" ink3) · (X 글 시각) + 저장했으면 작은 북마크
    private var metaLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(display.sourceLabel)
                .font(Typo.eyebrow)
                .foregroundStyle(Palette.ink3)
                .lineLimit(1)
            if let status = display.status {
                Text(" · " + status.text)
                    .font(status == .newToday ? Typo.eyebrowStrong : Typo.eyebrow)
                    .foregroundStyle(status == .newToday ? Palette.signal : Palette.ink3)
                    .lineLimit(1)
                    .layoutPriority(1)
            }
            if let tail = display.metaTail {
                Text(" · " + tail)
                    .font(Typo.eyebrow)
                    .foregroundStyle(Palette.ink3)
                    .lineLimit(1)
                    .fixedSize()
                    .layoutPriority(1)
            }
            if display.isSaved {
                Image(systemName: "bookmark.fill")
                    .resizable()
                    .scaledToFit()
                    .frame(width: savedMarkSize, height: savedMarkSize)
                    .foregroundStyle(Palette.accent)
                    .padding(.leading, 6)
                    .accessibilityHidden(true)
            }
        }
    }

    /// 오른쪽: 지표(굴러가는 숫자) 또는 시각·저장 날짜·"12월 4일 정리"(meta ink3, 강조할 숫자가 아님).
    @ViewBuilder
    private var trailingView: some View {
        switch display.trailing {
        case .metric(let parts):
            NewsRowMetric(parts: parts)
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

/// 브리핑 항목 저장본의 표시. 출처 타일과 같은 옅은 면 타일(accent)에 sunrise.
private struct BriefingMark: View {
    private let size: CGFloat
    @ScaledMetric(relativeTo: .footnote) private var scale: CGFloat = 1
    @Environment(\.colorScheme) private var colorScheme

    init(size: CGFloat) {
        self.size = size
    }

    var body: some View {
        let side = size * min(max(scale, 1), 1.4)
        Image(systemName: "sunrise.fill")
            .resizable()
            .scaledToFit()
            .frame(width: side * 0.46, height: side * 0.46)
            .foregroundStyle(Palette.accent)
            .frame(width: side, height: side)
            .background(Palette.accent.opacity(colorScheme == .dark ? 0.18 : 0.12),
                        in: RoundedRectangle(cornerRadius: side * 0.3, style: .continuous))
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
        let line = Clean.oneLine(ex.oneLine)
        let end: RowDisplay.Trailing
        if let on = Self.explainedOn(ex.generatedAt) {
            end = .text(on)
        } else {
            end = .empty
        }
        return RowDisplay(mark: .source(sourceKey),
                          sourceLabel: SourceStyle.label(sourceKey),
                          status: nil,
                          title: shortName,
                          subtitle: line == shortName ? nil : line,
                          trailing: end,
                          isSaved: isSaved)
    }

    /// 저장함 줄: 이름 / 한 줄 설명(oneLine·summary, 이름과 같으면 없음) / 출처 | "12월 6일 저장".
    static func savedDisplay(_ entry: SavedEntry) -> RowDisplay {
        let end = RowDisplay.Trailing.text(Self.savedOn(entry.savedAt))
        switch entry.kind {
        case .briefingItem:
            let sectionTitle: String? = entry.briefingSection?.title
            let label = ["아침 브리핑", sectionTitle].compactMap { $0 }.joined(separator: " · ")
            let itemName = Clean.text(entry.pick?.name) ?? Clean.text(entry.note?.name) ?? ""
            let line = Clean.text(entry.pick?.summary) ?? Clean.text(entry.note?.text)
            let title = itemName.isEmpty ? (line ?? "") : itemName
            return RowDisplay(mark: .briefing, sourceLabel: label, status: nil, title: title,
                              subtitle: line == title ? nil : line, trailing: end, isSaved: false)
        case .feedItem:
            if let item = entry.item {
                let line = ItemText.main(item, entry.explanation)
                let itemName = ItemText.name(item, entry.explanation)
                return RowDisplay(mark: .source(item.source),
                                  sourceLabel: SourceStyle.label(item.source, publisher: item.publisher),
                                  status: nil, title: itemName,
                                  subtitle: itemName == line ? nil : line, trailing: end, isSaved: false)
            }
            if let ex = entry.explanation {
                var display = Self.pastDisplay(ex, isSaved: false)
                display.trailing = end
                return display
            }
            return RowDisplay(mark: .source(""), sourceLabel: "", status: nil, title: entry.id,
                              subtitle: nil, trailing: end, isSaved: false)
        }
    }
}

// MARK: - 스켈레톤

/// FeedRow 한 줄 자리. RowLayout과 같은 치수: 위아래 14 / [타일 40(글자 크기 따라 1.4배까지)] 12
/// [이름 rowMain 1줄 / 2 / 한국어 rowSub 2줄(AX 4줄) / 4 / 출처 eyebrow 1줄] [오른쪽 숫자 자리].
/// 줄은 자연 높이라 받은 뒤 높이가 글 길이에 따라 다르다. 스켈레톤은 가장 흔한 모양(이름 1줄 + 한국어 2줄)을 그린다.
/// SkeletonRows(.feedRow)·TopicDetailSkeleton이 부른다.
struct FeedRowSkeleton: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .footnote) private var scale: CGFloat = 1

    init() {}

    private var large: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        let side = RowMetrics.tile * min(max(scale, 1), 1.4)
        HStack(alignment: .top, spacing: Space.m) {
            SkeletonBlock(width: side, height: side, radius: side * 0.3)
            VStack(alignment: .leading, spacing: 0) {
                SkeletonText(font: Typo.rowMain, lines: 1, widths: [.fraction(0.45)])
                SkeletonText(font: Typo.rowSub, lines: large ? 4 : 2, widths: [.fraction(1), .fraction(0.7)])
                    .padding(.top, 2)
                SkeletonText(font: Typo.eyebrow, lines: 1, widths: [.fraction(0.35)])
                    .padding(.top, Space.xs)
            }
            if !large {
                SkeletonText(font: Typo.numeral, lines: 1, widths: [.fixed(44)], trailing: true)
                    .frame(width: 52)
            }
        }
        .padding(.vertical, RowMetrics.vertical)
        .screenGutter()
    }
}
