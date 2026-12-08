import SwiftUI

// 소식 탭(명세 D-2, 가독성 명세 3-3): 상태 줄 → 고정 머리(구간·칩, X 구간은 칩 자리에 정렬 기준) →
// 목록(맨 위 정렬 기준 한 줄 → 줄들) → 끝 문구. 고정 머리 높이는 세 구간 모두 같다.
// 검색(D-2-3)과 '지난번에 여기까지' 구분선(D-2-2)은 Features 스위치로 켜고 끈다.
// X 구간(2026-12-08 결정): 하루 한 번 새로 만드는 X 피드(x-feed.json)의 글을 한국어 한 줄 요약으로 보인다. 칩이 없고,
// 줄을 누르면 X 원문을 X 앱(없으면 사파리)으로 연다(AppModel.openURL → LinkRouting. 앱 안 사파리는 X 로그인 벽에 막힘.
// 원문 전문은 앱에 없음). X 주소가 없는 빌드에서는 구간 자체가 없다.
// '지난번에 여기까지' 기준 갱신은 AppModel·RootView가 정해진 세 시점에만 한다(이 화면은 읽기만 함).

struct NewsView: View {
    var body: some View {
        TabShell(tab: .news) {
            NewsScreen()
        }
    }
}

// MARK: - 소식 화면

/// TabShell의 NavigationStack 안에서 그려진다.
private struct NewsScreen: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var query = ""
    /// 마지막으로 맨 위로 올린 goToNews 번호(다른 탭에 있을 때 온 것도 나타날 때 처리)
    @State private var handledResetToken = 0

    var body: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                if showsInlineSearch {
                    // 아이패드(제목 막대를 숨김): 목록 여백에 맞춘 화면 안 검색 칸. 아이폰은 막대의 .searchable.
                    // 목록 밖(스크롤 위)에 고정한다: 결과와 함께 밀려 올라가지 않고, 멀리 내려도 칸이 재사용되며 커서를 잃지 않는다
                    // (저장함 inlineBar와 같은 자리). 고정 머리(NewsHeader)는 스크롤 영역 맨 위, 곧 이 칸 바로 아래에 붙는다.
                    // 칸 위는 tabRootTitle의 8(탭 막대 아래 간격)이 그대로 준다.
                    // 아래 12: 상태 줄의 넓힌 누르는 영역(위 16)이 검색 칸에 겹치지 않게(12 + 상태 줄 위 4 = 16).
                    SearchField(text: $query, prompt: NewsSearch.prompt)
                        .screenGutter()
                        .padding(.bottom, Space.m)
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                        Color.clear
                            .frame(height: 0)
                            .id(NewsAnchor.top)
                        if showsStatus {
                            // ① 상태 줄(제목·검색 칸 아래 4). X 구간에서는 X 소식의 모은 시각·받기 실패를 보인다.
                            StatusLine(kind: showsX ? .x : .feed)
                                .screenGutter()
                                .padding(.top, Space.xs)
                        }
                        if !searchText.isEmpty {
                            // 검색하는 동안은 고정 머리를 숨기고 상태 줄만 남긴다.
                            SearchResultsView(query: searchText)
                        } else if showsX {
                            // X 구간은 피드가 없어도 머리(구간 선택)를 두고 목록 자리에서 상태를 보인다.
                            Section {
                                XListBody()
                            } header: {
                                NewsHeader()
                            }
                        } else if model.snapshot.feed == nil && !isWaiting {
                            noFeedState
                                .containerRelativeFrame(.vertical)
                        } else {
                            Section {
                                NewsListBody()
                            } header: {
                                NewsHeader()
                            }
                        }
                    }
                }
                .refreshable { [showsX] in
                    if showsX {
                        await model.refreshX(quiet: true)
                    } else {
                        await model.refresh(force: true, quiet: true)
                    }
                }
                // X 구간이 보일 때 받는다(이번 실행에서 처음이거나, 지난번에 실패했거나, 10분이 넘었으면).
                .task(id: model.newsSegment) {
                    if model.newsSegment == .x { model.refreshXIfStale() }
                }
                // goToNews(위젯 머리·끝맺음 상자·원형 위젯)마다 맨 위로. 화면이 나타날 때와 번호가 바뀔 때 본다.
                .task(id: model.newsResetToken) {
                    await scrollToTopIfReset(proxy)
                }
                // 구간·칩을 바꾸면 새 목록의 첫 줄부터
                .onChange(of: model.newsSegment) { _, _ in
                    proxy.scrollTo(NewsAnchor.top, anchor: .top)
                }
                .onChange(of: model.newsFilter) { _, _ in
                    proxy.scrollTo(NewsAnchor.top, anchor: .top)
                }
                // 아이패드: 카드의 위·아래 버튼으로 선택이 옮겨 가면 왼쪽 목록도 그 줄까지
                .onChange(of: selectedItemID) { _, id in
                    guard let id else { return }
                    withAnimation(reduceMotion ? nil : Motion.swap) {
                        proxy.scrollTo(NewsAnchor.item(id), anchor: nil)
                    }
                }
            }
        }
        .tabRootTitle("소식")
        .modifier(NewsSearch(query: $query, inline: inlineSearch))
    }

    /// 검색 칸을 화면 안에 두는지(아이패드에서 제목 막대를 숨길 때. 규칙은 TabRootChrome 한 곳)
    private var inlineSearch: Bool {
        Features.search && TabRootChrome.hidesBar(sizeClass)
    }

    /// 화면 안 검색 칸을 그리는지. 소식이 없고 받기도 끝난 빈 화면에서는 상태 줄처럼 숨긴다(검색 중이면 남긴다).
    private var showsInlineSearch: Bool {
        inlineSearch && (showsStatus || !query.isEmpty)
    }

    /// 첫 받기 전이거나 받는 중(캐시 없음)
    private var isWaiting: Bool {
        model.loading || !model.refreshedThisLaunch
    }

    /// 데이터가 없고 받기도 끝났으면 상태 줄 대신 빈 화면 하나만 둔다. X 구간은 머리가 남으므로 상태 줄 자리도 지킨다.
    private var showsStatus: Bool {
        showsX || model.snapshot.feed != nil || isWaiting
    }

    /// X 구간을 보이는지(X 주소가 없는 빌드에서는 늘 false)
    private var showsX: Bool {
        model.newsSegment == .x && XFeedStore.isEnabled
    }

    /// goToNews(끝맺음 상자·위젯 머리·원형 위젯·빈 화면 '소식 보기')가 온 뒤 아직 처리하지 않았으면
    /// 검색어가 남아 있어도 검색 결과 대신 도착한 구간·칩 목록을 그린다(그 사이 한 장면도 검색 결과가 보이지 않게).
    private var searchText: String {
        guard Features.search, handledResetToken == model.newsResetToken else { return "" }
        return query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var selectedItemID: String? {
        guard model.isRegular, case .item(let ref)? = model.nav.selection[.news] else { return nil }
        return ref.id
    }

    @MainActor
    private func scrollToTopIfReset(_ proxy: ScrollViewProxy) async {
        let token = model.newsResetToken
        guard token != handledResetToken else { return }
        handledResetToken = token
        // 도착 화면은 '해당 구간·칩, 맨 위'(B-3)이고 정렬 기준의 개수와 목록 개수가 같아야 하므로 검색어를 비운다.
        query = ""
        // 탭을 바꾸거나 스택을 비운 직후라 배치가 한 번 끝난 뒤 올린다.
        await Task.yield()
        proxy.scrollTo(NewsAnchor.top, anchor: .top)
    }

    /// 소식을 한 번도 받지 못했을 때(D-2 상태 표, D-7). 추세 탭과 같은 도우미라 같은 원인에 같은 문장이 나온다.
    private var noFeedState: some View {
        EmptyState.feedFailure(model.snapshot.feedFailure, retry: NewsActions.retry(model))
    }
}

/// 소식 탭 스크롤 대상
private enum NewsAnchor: Hashable {
    case top
    case item(String)
    case past(String)
}

/// 빈 화면 버튼(행동 하나)
@MainActor
private enum NewsActions {
    static func retry(_ model: AppModel) -> EmptyAction {
        EmptyAction(title: "다시 받기", run: { Task { await model.refresh(force: true) } })
    }

    static func showAll(_ model: AppModel) -> EmptyAction {
        EmptyAction(title: "전체 보기", run: { model.newsFilter = .all })
    }
}

/// 지금 고른 구간·칩의 목록. 머리(정렬 기준의 개수)와 목록이 같은 값을 쓴다.
private enum NewsList {
    /// 서버 순서 그대로. 같은 id가 겹치면 처음 것만(ForEach 식별용).
    static func items(_ snapshot: Snapshot, segment: NewsSegment, filter: NewsFilter) -> [TrendItem] {
        var seen = Set<String>()
        return filter.items(in: snapshot, segment: segment).filter { seen.insert($0.id).inserted }
    }

    /// 칩의 출처가 이번 수집에서 실패했는지(sources[].ok == false)
    static func sourceFailed(_ filter: NewsFilter, in snapshot: Snapshot) -> Bool {
        guard let key = filter.sourceKey, let sources = snapshot.feed?.sources else { return false }
        return sources.contains { $0.id == key && !$0.ok }
    }
}

/// 검색 필드[선택]. Features.search가 꺼지면 붙이지 않는다.
/// 아이폰은 막대의 .searchable, 아이패드(inline)는 NewsScreen이 목록 맨 위에 SearchField를 둔다(같은 query·같은 거르기).
private struct NewsSearch: ViewModifier {
    static let prompt = "기술 이름이나 설명으로 찾기"

    @Binding var query: String
    let inline: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if Features.search && !inline {
            content.searchable(text: $query, prompt: Self.prompt)
        } else {
            content
        }
    }
}

// MARK: - 고정 머리 (D-2 ②~③, 가독성 명세 3-3)

/// 구간 Picker → 칩 줄. 불투명 canvas 바탕 + 아래 구분선. 높이 = 8 + Picker 32 + 12 + 칩 줄 32 + 8(약 92).
/// X 구간은 칩이 없어(목록이 하나뿐) 칩 줄 자리에 같은 높이(ChipBar와 같은 @ScaledMetric .subheadline 32)로
/// X 정렬 기준 한 줄을 세로 가운데에 둔다. 그래서 구간을 바꿔도 머리 높이와 목록 시작점이 같다.
/// 지금 뜨는·새로 나온의 정렬 기준 글은 목록 맨 위(NewsListBody)에 있다.
struct NewsHeader: View {
    @EnvironmentObject private var model: AppModel
    @ScaledMetric(relativeTo: .subheadline) private var chipRowHeight: CGFloat = 32

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Picker("소식 구간", selection: $model.newsSegment) {
                ForEach(NewsSegment.shown, id: \.self) { segment in
                    Text(segment.title)
                        .tag(segment)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .screenGutter()
            .padding(.top, Space.s)

            Group {
                if model.newsSegment == .x {
                    Text(XText.criteria(model.xSnapshot.feed))
                        .font(Typo.meta)
                        .foregroundStyle(Palette.ink3)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: chipRowHeight, maxHeight: chipRowHeight,
                               alignment: .leading)
                        .screenGutter()
                } else {
                    ChipBar(options: NewsFilter.chips(for: model.newsSegment),
                            selection: $model.newsFilter,
                            title: { $0.title },
                            failed: { [snapshot = model.snapshot] chip in
                                NewsList.sourceFailed(chip, in: snapshot)
                            })
                }
            }
            .padding(.top, Space.m)
        }
        .padding(.bottom, Space.s)
        .background(Palette.canvas)
        .overlay(alignment: .bottom) {
            Hairline()
        }
    }
}

/// 지금 뜨는·새로 나온 목록 맨 위의 정렬 기준 한 줄(D-2 ④, 가독성 명세 3-3). meta ink3, 1줄 예약, 위 8 · 아래 4.
/// 받는 중(스켈레톤 위)·빈 화면(EmptyState 위)에도 같은 자리에 두어 받은 뒤 줄들이 아래로 튀지 않는다.
/// 스크롤하면 목록과 함께 올라간다.
private struct NewsCriteriaLine: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Typo.meta)
            .foregroundStyle(Palette.ink3)
            .lineLimit(1, reservesSpace: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .screenGutter()
            .padding(.top, Space.s)
            .padding(.bottom, Space.xs)
    }
}

// MARK: - 목록 (D-2 ⑤~⑧)

private struct NewsListBody: View {
    @EnvironmentObject private var model: AppModel

    private enum ListState {
        case waiting
        case rows([TrendItem])
        case sourceFailed(String)
        case noneToday
        case noneInSource
        case noneAtAll
    }

    var body: some View {
        // 구간·칩이 바뀌면 목록을 통째로 바꾸고 투명도로 넘긴다(Motion.swap).
        // 첫 받기의 회색 자리 → 받은 목록은 0.25초 투명도로 바꾼다(D-0-3).
        // 정렬 기준 한 줄은 받는 중·빈 화면·목록 모두 맨 위 같은 자리에 있다(가독성 명세 3-3).
        ZStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 0) {
                NewsCriteriaLine(text: criteria)
                stateView
            }
            .id(hasFeed ? listKey : listKey + "|waiting")
            .transition(.opacity)
        }
        .animation(Motion.swap, value: listKey)
        .animation(.easeInOut(duration: 0.25), value: hasFeed)
    }

    /// 정렬 기준 문구(D-2 표). '오늘 처음'의 개수는 실제 목록에서 센다.
    private var criteria: String {
        let filter = model.newsFilter
        let segment = model.newsSegment
        guard model.snapshot.feed != nil else {
            // 받기 전에는 개수를 모르므로 '오늘 처음' 기준 문구는 비워 둔다(자리는 지킴).
            return filter == .newToday ? " " : filter.criteria(count: 0, segment: segment)
        }
        let count = NewsList.items(model.snapshot, segment: segment, filter: filter).count
        return filter.criteria(count: count, segment: segment)
    }

    private var listKey: String {
        model.newsSegment.rawValue + "|" + model.newsFilter.rawValue
    }

    private var hasFeed: Bool {
        model.snapshot.feed != nil
    }

    private var listState: ListState {
        guard model.snapshot.feed != nil else { return .waiting }
        let filter = model.newsFilter
        let items = NewsList.items(model.snapshot, segment: model.newsSegment, filter: filter)
        if !items.isEmpty { return .rows(items) }
        if NewsList.sourceFailed(filter, in: model.snapshot) { return .sourceFailed(filter.title) }
        switch filter {
        case .newToday: return .noneToday
        case .all: return .noneAtAll
        default: return .noneInSource
        }
    }

    @ViewBuilder
    private var stateView: some View {
        switch listState {
        case .waiting:
            SkeletonRows(.feedRow, count: 6)
        case .rows(let items):
            rows(items)
        case .sourceFailed(let name):
            EmptyState(symbol: .system("exclamationmark.circle"),
                       title: "\(name)에서 받지 못했어요",
                       action: NewsActions.retry(model))
                .containerRelativeFrame(.vertical) { length, _ in length * 0.65 }
        case .noneToday:
            EmptyState(title: "오늘 처음 잡힌 기술은 아직 없어요", action: NewsActions.showAll(model))
                .containerRelativeFrame(.vertical) { length, _ in length * 0.65 }
        case .noneInSource:
            EmptyState(title: "지금은 올라온 것이 없어요", action: NewsActions.showAll(model))
                .containerRelativeFrame(.vertical) { length, _ in length * 0.65 }
        case .noneAtAll:
            EmptyState(title: "지금은 올라온 것이 없어요", action: NewsActions.retry(model))
                .containerRelativeFrame(.vertical) { length, _ in length * 0.65 }
        }
    }

    private func rows(_ items: [TrendItem]) -> some View {
        let segment = model.newsSegment
        let scope = PagingScope(label: model.newsFilter.scopeLabel(segment: segment), ids: items.map(\.id))
        let lastSeen = Features.seenDivider ? SeenMarks.lastSeenFreshAt : nil
        let entries = NewsEntry.make(items, segment: segment, lastSeen: lastSeen, now: Date())
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(entries) { entry in
                if entry.seenDividerBefore {
                    SeenDivider()
                }
                if let day = entry.dayTitle {
                    GroupTitle(day, first: entry.firstDay)
                }
                if entry.hairlineBefore {
                    Hairline().screenGutter()
                }
                FeedRowButton(item: entry.item, trailing: segment == .hot ? .metric : .time, scope: scope)
                    .id(NewsAnchor.item(entry.item.id))
                    .appearIn(entry.index)
            }
            // ⑧ 끝
            Text(footerText(count: items.count))
                .font(Typo.fine)
                .foregroundStyle(Palette.ink3)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .screenGutter()
                .padding(.top, Space.xl)
                .padding(.bottom, 48)
        }
    }

    /// "여기까지 12개예요 · 오전 9:13 기준"
    private func footerText(count: Int) -> String {
        let base = "여기까지 \(count)개예요"
        guard let generated = TimeText.date(model.snapshot.feed?.generatedAt) else { return base }
        return base + " · " + TimeText.clock(generated, now: Date()) + " 기준"
    }
}

// MARK: - X 구간 목록

/// X 글 목록(서버 순서 = 반응이 큰 순서). 줄은 FeedRow 뼈대이고, 누르면 X 원문을 X 앱(없으면 사파리)으로 연다(LinkRouting).
/// 받은 것이 없으면 회색 자리(받는 중) 또는 원인별 빈 화면 하나. 받은 것이 있으면 받기에 실패해도 그대로 보인다
/// (실패는 상태 줄이 한 문장과 '다시 받기'로 알림).
private struct XListBody: View {
    @EnvironmentObject private var model: AppModel

    private enum ListState {
        case waiting
        case rows([XEntry])
        case failed(LoadFailure?)
        case empty
    }

    var body: some View {
        // 첫 받기의 회색 자리 → 받은 목록은 0.25초 투명도로 바꾼다(D-0-3).
        ZStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 0) {
                stateView
            }
            .id(hasFeed ? "x" : "x|waiting")
            .transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.25), value: hasFeed)
    }

    private var hasFeed: Bool {
        model.xSnapshot.feed != nil
    }

    private var listState: ListState {
        guard let feed = model.xSnapshot.feed else {
            if model.xLoading || !model.xRefreshedThisLaunch { return .waiting }
            return .failed(model.xSnapshot.failure)
        }
        let entries = XEntry.make(feed.items ?? [])
        return entries.isEmpty ? .empty : .rows(entries)
    }

    private var retry: EmptyAction {
        EmptyAction(title: "다시 받기", run: { [model] in Task { await model.refreshX() } })
    }

    @ViewBuilder
    private var stateView: some View {
        switch listState {
        case .waiting:
            SkeletonRows(.feedRow, count: 6)
        case .rows(let entries):
            rows(entries)
        case .failed(let failure):
            EmptyState.xFailure(failure, retry: retry)
                .containerRelativeFrame(.vertical) { length, _ in length * 0.65 }
        case .empty:
            EmptyState(title: "지금은 올라온 것이 없어요", action: retry)
                .containerRelativeFrame(.vertical) { length, _ in length * 0.65 }
        }
    }

    private func rows(_ entries: [XEntry]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(entries) { entry in
                if entry.index > 0 {
                    Hairline().screenGutter()
                }
                XRowButton(post: entry.post)
                    .appearIn(entry.index)
            }
            // ⑧ 끝
            Text(footerText(count: entries.count))
                .font(Typo.fine)
                .foregroundStyle(Palette.ink3)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .screenGutter()
                .padding(.top, Space.xl)
                .padding(.bottom, 48)
        }
    }

    /// "여기까지 30개예요 · 오전 8:40 기준"
    private func footerText(count: Int) -> String {
        let base = "여기까지 \(count)개예요"
        guard let generated = TimeText.date(model.xSnapshot.feed?.generatedAt) else { return base }
        return base + " · " + TimeText.clock(generated, now: Date()) + " 기준"
    }
}

/// X 목록 한 줄. 같은 id가 겹치면 처음 것만(ForEach 식별용).
private struct XEntry: Identifiable {
    let post: XPost
    let index: Int

    var id: String { post.id }

    static func make(_ posts: [XPost]) -> [XEntry] {
        var seen = Set<String>()
        let unique = posts.filter { seen.insert($0.id).inserted }
        return unique.enumerated().map { XEntry(post: $0.element, index: $0.offset) }
    }
}

/// 목록 한 줄과 그 앞에 둘 것(구분선·날짜 머리·'지난번에 여기까지')
private struct NewsEntry: Identifiable {
    let item: TrendItem
    let index: Int
    let dayTitle: String?
    /// dayTitle이 목록의 첫 날짜 머리인지(위 간격 16, 다음 묶음부터 24)
    let firstDay: Bool
    let seenDividerBefore: Bool
    let hairlineBefore: Bool

    var id: String { item.id }

    /// 새로 나온 구간에서만 날짜 머리(KST)와 '지난번에 여기까지'를 넣는다.
    /// 구분선은 기준값이 있고, 위·아래에 항목이 모두 있을 때만 publishedAt ≤ 기준값인 첫 줄 앞에 둔다.
    static func make(_ items: [TrendItem], segment: NewsSegment, lastSeen: Date?, now: Date) -> [NewsEntry] {
        let fresh = segment == .fresh
        let dates = items.map { TimeText.date($0.publishedAt) }

        var seenIndex: Int?
        if fresh, let lastSeen {
            let first = dates.firstIndex { date in
                guard let date else { return false }
                return date <= lastSeen
            }
            if let first, first > 0 { seenIndex = first }
        }

        var result: [NewsEntry] = []
        var lastDay: String?
        for (i, item) in items.enumerated() {
            var dayTitle: String?
            var firstDay = false
            if fresh, let date = dates[i] {
                let day = TimeText.kstDay(date)
                if day != lastDay {
                    dayTitle = title(forDay: day, now: now)
                    firstDay = lastDay == nil
                    lastDay = day
                }
            }
            let divider = i == seenIndex
            result.append(NewsEntry(item: item,
                                    index: i,
                                    dayTitle: dayTitle,
                                    firstDay: firstDay,
                                    seenDividerBefore: divider,
                                    hairlineBefore: i > 0 && !divider && dayTitle == nil))
        }
        return result
    }

    /// "오늘" / "어제" / "12월 5일"
    static func title(forDay day: String, now: Date) -> String {
        switch TimeText.dayLabel(day, now: now) {
        case .today: return "오늘"
        case .yesterday: return "어제"
        case .older(let monthDay): return monthDay
        case .unknown: return TimeText.monthDay(day)
        }
    }
}

// MARK: - 묶음 머리·구분선

/// 새로 나온 목록의 날짜 머리("오늘"·"어제"·"12월 5일")와 검색 결과 묶음 이름("지금 목록"·"지난 설명").
/// 모든 구역·날짜 머리와 같은 SectionHeader(20 bold ink)다. 위 = 첫 묶음 16 · 다음 묶음부터 24, 아래 4.
/// 바로 다음 줄 앞에는 구분선을 두지 않는다.
private struct GroupTitle: View {
    private let title: String
    private let first: Bool

    init(_ title: String, first: Bool) {
        self.title = title
        self.first = first
    }

    var body: some View {
        SectionHeader(title)
            .padding(.top, first ? Space.l : Space.xl)
            .padding(.bottom, Space.xs)
            .screenGutter()
    }
}

/// 구분선 — "지난번에 여기까지 봤어요" — 구분선 (fine ink3 가운데, 위아래 12)
struct SeenDivider: View {
    var body: some View {
        HStack(spacing: Space.s) {
            Hairline()
            Text("지난번에 여기까지 봤어요")
                .font(Typo.fine)
                .foregroundStyle(Palette.ink3)
                .lineLimit(1)
                .fixedSize()
            Hairline()
        }
        .padding(.vertical, Space.m)
        .screenGutter()
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 검색 결과 (D-2-3)

/// 모든 피드 목록 + 지난 설명(explain.items)에서 title·name·oneLine·what을 대소문자 없이 찾는다.
/// 묶음: "지금 목록"(FeedRow) / "지난 설명"(피드에 없는 설명). 넘기기 범위는 "검색 결과".
struct SearchResultsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bookmarks: Bookmarks
    @Environment(\.navOrigin) private var origin
    @Environment(\.appTab) private var tab
    private let query: String

    init(query: String) {
        self.query = query
    }

    var body: some View {
        results(SearchMatch.find(query, in: model.snapshot))
    }

    @ViewBuilder
    private func results(_ match: SearchMatch) -> some View {
        if match.isEmpty {
            // 비었을 때는 레이더 고리(0-1 #22). 저장함 검색 결과 없음과 같은 기호.
            EmptyState(title: "‘\(match.query)’ 검색 결과가 없어요")
                .containerRelativeFrame(.vertical) { length, _ in length * 0.65 }
        } else {
            if !match.items.isEmpty {
                GroupTitle("지금 목록", first: true)
                ForEach(match.items.indices, id: \.self) { i in
                    if i > 0 { Hairline().screenGutter() }
                    FeedRowButton(item: match.items[i], trailing: .metric, scope: match.scope)
                        .id(NewsAnchor.item(match.items[i].id))
                }
            }
            if !match.past.isEmpty {
                GroupTitle("지난 설명", first: match.items.isEmpty)
                ForEach(match.past.indices, id: \.self) { i in
                    if i > 0 { Hairline().screenGutter() }
                    pastRow(match.past[i], scope: match.scope)
                }
            }
            Color.clear
                .frame(height: 48)
        }
    }

    /// 지난 설명 줄: 누르면 그 설명의 기술 카드(모델이 지난 설명으로 찾아 보여 줌).
    private func pastRow(_ ex: Explanation, scope: PagingScope) -> some View {
        let route = Route.item(ItemRef(id: ex.id,
                                       url: Clean.text(ex.url),
                                       title: Clean.text(ex.name),
                                       source: SearchMatch.source(of: ex),
                                       scope: scope))
        return Button {
            model.open(route, origin: origin)
        } label: {
            FeedRow(past: ex, isSaved: bookmarks.contains(id: ex.id), isSelected: model.isSelected(route, in: tab))
        }
        .buttonStyle(RowPressStyle())
        .contextMenu {
            pastMenu(ex)
        }
        .id(NewsAnchor.past(ex.id))
    }

    /// 꾹 누르기: 저장/저장 취소 · 원문 열기(주소가 X면 "X에서 열기", LinkRouting.menuTitle) · 공유
    @ViewBuilder
    private func pastMenu(_ ex: Explanation) -> some View {
        Button {
            bookmarks.toggle(Bookmarks.entry(past: ex))
        } label: {
            if bookmarks.contains(id: ex.id) {
                Label("저장 취소", systemImage: "bookmark.slash")
            } else {
                Label("저장", systemImage: "bookmark")
            }
        }
        if let raw = Clean.text(ex.url), let url = URL(string: raw) {
            Button {
                model.openURL(raw)
            } label: {
                Label(LinkRouting.menuTitle(raw), systemImage: "arrow.up.right")
            }
            ShareLink(item: url) {
                Label("공유", systemImage: "square.and.arrow.up")
            }
        }
    }
}

/// 검색 결과(순수 값)
private struct SearchMatch {
    var query: String
    var items: [TrendItem]
    var past: [Explanation]

    var isEmpty: Bool {
        items.isEmpty && past.isEmpty
    }

    var scope: PagingScope {
        PagingScope(label: "검색 결과", ids: items.map(\.id) + past.map(\.id))
    }

    static func find(_ raw: String, in snapshot: Snapshot) -> SearchMatch {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return SearchMatch(query: q, items: [], past: []) }

        let all = snapshot.allItems()
        let items = all.filter { item in
            let ex = snapshot.explanation(item)
            return matches(q, [item.title, ex?.name, ex?.oneLine, ex?.what])
        }

        // 지난 설명: 피드에 없는 것(같은 id·같은 원문 주소가 피드에 있으면 '지금 목록' 쪽이 맡는다)
        let feedIDs = Set(all.map(\.id))
        let feedURLs = Set(all.map(\.url))
        let stored: [Explanation] = snapshot.explain.map { Array($0.items.values) } ?? []
        let past = stored
            .filter { ex in
                if feedIDs.contains(ex.id) { return false }
                if let url = ex.url, feedURLs.contains(url) { return false }
                return matches(q, [ex.name, ex.oneLine, ex.what])
            }
            .map { (ex: $0, date: TimeText.date($0.generatedAt) ?? .distantPast) }
            .sorted { a, b in
                if a.date != b.date { return a.date > b.date }
                return a.ex.id < b.ex.id
            }
            .map { $0.ex }
        return SearchMatch(query: q, items: items, past: past)
    }

    /// 설명의 출처: source 필드, 없으면 id 앞부분("github:owner/repo" → "github")
    static func source(of ex: Explanation) -> String? {
        if let source = Clean.text(ex.source) { return source }
        guard let colon = ex.id.firstIndex(of: ":") else { return nil }
        return String(ex.id[..<colon])
    }

    private static func matches(_ q: String, _ fields: [String?]) -> Bool {
        fields.contains { field in
            guard let field else { return false }
            return field.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }
}
